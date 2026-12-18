mod scope;

use core::fmt::Write as _;
use core::num::NonZeroU16;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use anyhow::{Context, Result, bail, ensure};
use clap::Parser;
use tracing_subscriber::EnvFilter;

use autd3_rs::commands::{
    Clear, Command, FixedCompletionTime, FixedUpdateRate, FociStm, FociStmOption, GpioOut,
    Modulation, PWE_TABLE_SIZE, Pattern, PatternStm, PatternStmOption, PhaseDepth, SetGpioOut,
    SetOutputMask, SetPulseWidthTable, SetSilencer, SilencerConfig, StmIntensity, Synchronize,
    each,
};
use autd3_rs::common::ULTRASOUND_PERIOD;
use autd3_rs::geometry::{Autd3, Geometry, offset};
use autd3_rs::protocol::DeviceErrorCode;
use autd3_rs::units::mm;
use autd3_rs::value::{
    ControlPoint, ControlPoints, Intensity, LoopBehavior, ModulationBank, PatternBank, Phase,
    PulseWidth, SamplingConfig, SysTime, TransitionMode,
};
use autd3_rs::{Controller, ExecAt, Frames, Interface, TransportOption};
use autd3_rs_firmware_emulator::{Device, pwm_levels};

use crate::scope::Scope;

#[derive(Parser)]
#[command(name = "autd3-rs-emulator-match", about)]
struct Cli {
    #[arg(long)]
    interface: Option<String>,
    #[arg(
        long,
        default_value_t = 2,
        help = "Device count of the geometry. Device 1 GPIO[0] triggers the PicoScope, so at least 2."
    )]
    devices: usize,
    #[arg(
        long,
        default_value_t = 10,
        conflicts_with = "duration",
        help = "Number of random settings to compare"
    )]
    trials: u64,
    #[arg(
        long,
        value_parser = |s: &str| Duration::try_from(s.parse::<jiff::SignedDuration>()?),
        help = "Keep comparing random settings for this long instead of --trials, e.g. 10m"
    )]
    duration: Option<Duration>,
    #[arg(
        long,
        help = "Seed of the first trial; trial n uses seed + n. Rerun one trial with --seed S --trials 1"
    )]
    seed: Option<u64>,
    #[arg(
        long,
        default_value_t = 1025,
        allow_negative_numbers = true,
        help = "Ticks the hardware PwmOut lags the emulator; a trial that matches only at another lag fails"
    )]
    expected_lag: isize,
}

struct SplitMix64(u64);

#[allow(clippy::cast_possible_truncation)]
impl SplitMix64 {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let z = (self.0 ^ (self.0 >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        let z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    fn below(&mut self, n: u64) -> u64 {
        self.next() % n
    }

    fn byte(&mut self) -> u8 {
        self.next() as u8
    }

    fn at_least_one(&mut self, n: u64) -> NonZeroU16 {
        NonZeroU16::MIN.saturating_add(self.below(n) as u16)
    }

    fn loop_behavior(&mut self) -> LoopBehavior {
        if self.below(2) == 0 {
            LoopBehavior::Infinite
        } else {
            LoopBehavior::Finite(self.at_least_one(4))
        }
    }
}

async fn send_to_hardware_and_emulator<C: Command>(
    client: &Controller,
    emulator: &mut Device,
    cmd: C,
) -> Result<()> {
    for frame in &Frames::encode(client.geometry(), cmd)? {
        client.discard_unread_replies()?;
        tokio::time::timeout(Duration::from_millis(200), async {
            let msg_id = client.send_frame(frame, ExecAt::Immediate).await?;
            client.collect(msg_id).await?.check()
        })
        .await
        .context("not every device replied within 200 ms")??;
        let datagram = frame.datagram_for(0);
        let mut bytes = vec![0, datagram.cmd.as_u8(), 0, 0, 0, 0];
        bytes.extend_from_slice(datagram.payload());
        let status = emulator.send(&bytes).status;
        ensure!(
            status == DeviceErrorCode::None,
            "the emulator rejected {:?} with {status:?}",
            datagram.cmd
        );
    }
    Ok(())
}

#[allow(clippy::too_many_lines, clippy::cast_possible_truncation)]
#[tokio::main(flavor = "multi_thread")]
async fn main() -> Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new("warn")),
        )
        .with_writer(std::io::stderr)
        .init();

    let cli = Cli::parse();
    ensure!(
        cli.devices >= 2,
        "device 1 GPIO[0] triggers the PicoScope, so --devices must be at least 2"
    );
    let scope = Scope::open().context("opening the PicoScope")?;
    let geometry = Geometry::new((0..cli.devices).map(|_| Autd3::default()));
    let client = Controller::open(
        &geometry,
        &TransportOption {
            iface: cli
                .interface
                .clone()
                .map_or(Interface::Auto, Interface::Name),
            ..TransportOption::default()
        },
    )
    .await
    .context("opening the devices")?;
    client.send(Clear).await?;
    client.send(Synchronize).await?;

    let base_seed = cli.seed.unwrap_or_else(|| {
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(0, |d| u64::from(d.subsec_nanos()))
    });
    println!(
        "Each device drives one random transducer with 1-4/512 pulse widths; \
         device 0 GPIO[1] is compared tick by tick with the emulator"
    );

    let period_ns = u64::try_from(ULTRASOUND_PERIOD.as_nanos())?;
    let deadline = cli.duration.map(|d| Instant::now() + d);
    let (mut ran, mut matched) = (0u64, 0u64);
    let mut failures = Vec::new();
    tokio::select! {
        () = async {
            for seed in base_seed.. {
                if deadline.map_or(ran == cli.trials, |d| Instant::now() >= d) {
                    break;
                }
                let mut settings = String::new();
                let trial = Box::pin(async {
                    let mut rng = SplitMix64(seed);
                    let mut emulator = Device::new(geometry[0].num_transducers());
                    emulator
                        .fpga_mut()
                        .update_with_sys_time(client.device_time_now()?.sys_time());
                    send_to_hardware_and_emulator(&client, &mut emulator, Clear).await?;
                    tokio::time::sleep(Duration::from_millis(50)).await;

                    let start_period = client.device_time_now()?.sys_time() / period_ns + 40_000;
                    let start = SysTime::from_nanos(start_period * period_ns);
                    let transition_offset_ns = if rng.below(2) == 0 {
                        0
                    } else {
                        rng.below(period_ns)
                    };
                    let transition_mode = TransitionMode::SysTime {
                        time: start + Duration::from_nanos(transition_offset_ns),
                    };
                    let tr = rng.below(geometry[0].num_transducers() as u64) as u8;

                    let mut table = [PulseWidth::ZERO; PWE_TABLE_SIZE];
                    for pulse_width in &mut table[1..] {
                        *pulse_width = PulseWidth::new(1 + rng.below(4) as u16)?;
                    }
                    send_to_hardware_and_emulator(&client, &mut emulator, SetPulseWidthTable { table })
                        .await?;
                    send_to_hardware_and_emulator(
                        &client,
                        &mut emulator,
                        SetOutputMask {
                            masks: geometry
                                .iter()
                                .map(|dev| {
                                    (0..dev.num_transducers())
                                        .map(|i| i == usize::from(tr))
                                        .collect()
                                })
                                .collect(),
                        },
                    )
                    .await?;
                    let silencer = if rng.below(2) == 0 {
                        SilencerConfig::FixedCompletionTime(FixedCompletionTime {
                            intensity: ULTRASOUND_PERIOD * (1 + rng.below(40) as u32),
                            phase: ULTRASOUND_PERIOD * (1 + rng.below(40) as u32),
                            strict_mode: false,
                        })
                    } else {
                        SilencerConfig::FixedUpdateRate(FixedUpdateRate {
                            intensity: rng.at_least_one(4096),
                            phase: rng.at_least_one(4096),
                        })
                    };
                    send_to_hardware_and_emulator(&client, &mut emulator, SetSilencer::new(silencer))
                        .await?;
                    send_to_hardware_and_emulator(
                        &client,
                        &mut emulator,
                        each(|dev| {
                            Some(SetGpioOut {
                                outputs: match dev.idx() {
                                    0 => [
                                        GpioOut::BaseSignal,
                                        GpioOut::PwmOut(tr),
                                        GpioOut::Off,
                                        GpioOut::Off,
                                    ],
                                    1 => [
                                        GpioOut::SysTimeEq(start),
                                        GpioOut::Off,
                                        GpioOut::Off,
                                        GpioOut::Off,
                                    ],
                                    _ => [GpioOut::Off; 4],
                                },
                            })
                        }),
                    )
                    .await?;

                    let mod_size = 2 + rng.below(63);
                    let mod_data: Vec<u8> = (0..mod_size).map(|_| rng.byte()).collect();
                    let mod_config = SamplingConfig::new(rng.at_least_one(20));
                    let mod_loop = rng.loop_behavior();
                    send_to_hardware_and_emulator(
                        &client,
                        &mut emulator,
                        Modulation {
                            loop_behavior: mod_loop,
                            transition_mode,
                            ..Modulation::with_bank(ModulationBank::B1, mod_config, &mod_data)
                        },
                    )
                    .await?;

                    let random_phases = |rng: &mut SplitMix64| -> Vec<Vec<Phase>> {
                        geometry
                            .iter()
                            .map(|dev| (0..dev.num_transducers()).map(|_| Phase(rng.byte())).collect())
                            .collect()
                    };
                    let random_intensities = |rng: &mut SplitMix64| -> Vec<Vec<Intensity>> {
                        geometry
                            .iter()
                            .map(|dev| {
                                (0..dev.num_transducers())
                                    .map(|_| Intensity(rng.byte()))
                                    .collect()
                            })
                            .collect()
                    };
                    let stm_size = 2 + rng.below(31) as usize;
                    let stm_config = SamplingConfig::new(rng.at_least_one(20));
                    let stm_loop = rng.loop_behavior();
                    let pattern_summary = match rng.below(3) {
                        0 => {
                            let phases = random_phases(&mut rng);
                            let intensities = random_intensities(&mut rng);
                            send_to_hardware_and_emulator(
                                &client,
                                &mut emulator,
                                Pattern {
                                    transition_mode,
                                    ..Pattern::with_bank(PatternBank::B1, &phases, &intensities)
                                },
                            )
                            .await?;
                            "Pattern".to_string()
                        }
                        1 => {
                            let phases: Vec<_> =
                                (0..stm_size).map(|_| random_phases(&mut rng)).collect();
                            let same_for_all_indices = random_intensities(&mut rng);
                            let per_index: Vec<_> =
                                (0..stm_size).map(|_| random_intensities(&mut rng)).collect();
                            let (label, intensities, phase_depth) = match rng.below(4) {
                                0 => (
                                    "Uniform",
                                    StmIntensity::Uniform(Intensity(rng.byte())),
                                    PhaseDepth::Bits8,
                                ),
                                1 => (
                                    "Uniform",
                                    StmIntensity::Uniform(Intensity(rng.byte())),
                                    PhaseDepth::Bits4,
                                ),
                                2 => (
                                    "SameForAllIndices",
                                    StmIntensity::SameForAllIndices(&same_for_all_indices),
                                    PhaseDepth::Bits8,
                                ),
                                _ => (
                                    "PerIndex",
                                    StmIntensity::PerIndex(&per_index),
                                    PhaseDepth::Bits8,
                                ),
                            };
                            send_to_hardware_and_emulator(
                                &client,
                                &mut emulator,
                                PatternStm::new(
                                    stm_config,
                                    &phases,
                                    intensities,
                                    PatternStmOption {
                                        bank: PatternBank::B1,
                                        phase_depth,
                                        loop_behavior: stm_loop,
                                        transition_mode,
                                    },
                                ),
                            )
                            .await?;
                            format!(
                                "PatternStm {{ size: {stm_size}, {stm_config:?}, {label}, {phase_depth:?}, {stm_loop:?} }}"
                            )
                        }
                        _ => {
                            let num_foci = 1 + rng.below(8) as usize;
                            let center = geometry.center();
                            let points: Vec<ControlPoints> = (0..stm_size)
                                .map(|_| {
                                    let foci: Vec<ControlPoint> = (0..num_foci)
                                        .map(|_| {
                                            ControlPoint::new(
                                                center
                                                    + offset(
                                                        (rng.below(201) as f32 - 100.0) * mm,
                                                        (rng.below(201) as f32 - 100.0) * mm,
                                                        (50.0 + rng.below(251) as f32) * mm,
                                                    ),
                                                Phase(rng.byte()),
                                            )
                                        })
                                        .collect();
                                    ControlPoints::new(foci, Intensity(rng.byte()))
                                })
                                .collect();
                            send_to_hardware_and_emulator(
                                &client,
                                &mut emulator,
                                FociStm::new(
                                    stm_config,
                                    &points,
                                    FociStmOption {
                                        bank: PatternBank::B1,
                                        loop_behavior: stm_loop,
                                        transition_mode,
                                        ..Default::default()
                                    },
                                ),
                            )
                            .await?;
                            format!(
                                "FociStm {{ size: {stm_size}, foci: {num_foci}, {stm_config:?}, {stm_loop:?} }}"
                            )
                        }
                    };
                    settings = format!(
                        "transition at period {start_period} + {transition_offset_ns} ns, transducer {tr}, {silencer:?}, Modulation {{ size: {mod_size}, {mod_config:?}, {mod_loop:?} }}, {pattern_summary}"
                    );
                    ensure!(
                        client.device_time_now()? + Duration::from_millis(100) < start,
                        "the settings did not reach the devices in time for the transition"
                    );

                    let window = Duration::from_millis(10);
                    scope.arm(window, 2)?;
                    let waves = scope.collect(window, Duration::from_secs(3)).await?;
                    let [base, pwm, trigger, _] = &waves;
                    let trigger_at = *trigger
                        .rises
                        .first()
                        .context("device 1 GPIO[0] shows no SysTimeEq pulse")?;
                    ensure!(base.rises.len() > 2, "device 0 GPIO[0] shows no BaseSignal");
                    let start_index = base.rises.partition_point(|&r| r < trigger_at - 12_500.0);
                    let periods = base.rises.len() - 1;
                    let tick_ns = (base.rises[periods] - base.rises[0]) / periods as f64 / 512.0;
                    let measured: Vec<bool> = base.rises[..periods]
                        .iter()
                        .flat_map(|&rise| {
                            (0..512).map(move |j| pwm.is_high_at(rise + (f64::from(j) + 0.5) * tick_ns))
                        })
                        .collect();

                    let first_period = start_period - start_index as u64;
                    let mut silencer_phase = emulator.fpga().silencer_emulator_phase(0);
                    let mut silencer_intensity = emulator.fpga().silencer_emulator_intensity(0);
                    let emulated: Vec<(u16, u8)> = (first_period - 4..first_period + periods as u64 + 4)
                        .map(|period| {
                            emulator.fpga_mut().update_with_sys_time(period * period_ns);
                            let fpga = emulator.fpga();
                            let (phases, intensities) = fpga.emissions();
                            let modulated = u16::from(intensities[usize::from(tr)].0)
                                * u16::from(fpga.modulation())
                                / 255;
                            (
                                fpga.output_pulse_width(usize::from(
                                    silencer_intensity.apply(modulated as u8),
                                )),
                                silencer_phase.apply(phases[usize::from(tr)].0),
                            )
                        })
                        .collect();
                    let expected: Vec<bool> = emulated
                        .iter()
                        .flat_map(|&(pulse_width, phase)| pwm_levels(pulse_width, phase))
                        .collect();

                    let (offset, mismatches) = (0..=4096)
                        .map(|offset| {
                            (
                                offset,
                                measured
                                    .iter()
                                    .zip(&expected[offset..])
                                    .filter(|(m, e)| m != e)
                                    .count(),
                            )
                        })
                        .min_by_key(|&(offset, mismatches)| {
                            (mismatches, (2048 - offset.cast_signed()).abs_diff(cli.expected_lag))
                        })
                        .context("the emulated waveform is empty")?;
                    let aligned = &expected[offset..][..measured.len()];
                    let lag = 2048 - offset.cast_signed();
                    let ok = mismatches == 0 && lag == cli.expected_lag;
                    let mut details = format!(
                        "    {mismatches} of {} ticks differ ({} high in the emulator), the hardware lags the emulator by {lag} ticks (expected {})",
                        measured.len(),
                        aligned.iter().filter(|&&high| high).count(),
                        cli.expected_lag
                    );
                    if let Some(tick) = measured.iter().zip(aligned).position(|(m, e)| m != e) {
                        let period = tick / 512;
                        let high_ticks = |levels: &[bool]| -> Vec<usize> {
                            (0..512).filter(|&j| levels[period * 512 + j]).collect()
                        };
                        write!(
                            details,
                            "\n    first difference in period {} from the transition: emulator (pulse width, phase) {:?} is high at {:?}, the hardware at {:?}",
                            period.cast_signed() - start_index.cast_signed(),
                            emulated[(tick + offset) / 512],
                            high_ticks(aligned),
                            high_ticks(&measured)
                        )?;
                    }
                    anyhow::Ok((ok, details))
                })
                .await;
                ran += 1;
                let report = match &trial {
                    Ok((ok, details)) => format!(
                        "{} seed {seed}: {settings}\n{details}",
                        if *ok { "[OK]" } else { "[FAIL]" }
                    ),
                    Err(e) => format!("[ERROR] seed {seed}: {settings}\n    {e:#}"),
                };
                println!("{report}");
                if matches!(trial, Ok((true, _))) {
                    matched += 1;
                } else {
                    failures.push(report);
                }
            }
        } => {}
        _ = tokio::signal::ctrl_c() => {}
    }
    let cleared = client.send(Clear).await;
    if !failures.is_empty() {
        println!("\n{} failed trials:", failures.len());
        for report in &failures {
            println!("{report}");
        }
    }
    cleared?;
    println!("{matched} of {ran} trials matched the emulator (first seed {base_seed})");
    if matched != ran {
        bail!("{} trials failed", ran - matched);
    }
    Ok(())
}
