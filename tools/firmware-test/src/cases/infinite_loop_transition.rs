use core::num::NonZeroU16;
use std::time::Duration;

use anyhow::{Context, Result};

use autd3_rs::commands::{ActivatePatternBank, EmulateGpioIn, GpioOut, SetGpioOut, SetSilencer};
use autd3_rs::common::ULTRASOUND_PERIOD;
use autd3_rs::value::{
    GpioIn, Intensity, LoopBehavior, PatternBank, SamplingConfig, SysTime, TransitionMode,
};

use crate::Ctx;
use crate::cases::pattern_util::{buffers, write_pattern_bank, write_pattern_stm_bank};
use crate::scope::{channel_name, verdict};

async fn activate(ctx: &Ctx<'_>, bank: PatternBank, transition_mode: TransitionMode) -> Result<()> {
    ctx.send(ActivatePatternBank {
        bank,
        transition_mode,
    })
    .await
    .with_context(|| {
        format!("the firmware rejected {transition_mode:?} onto the infinite-loop bank {bank:?}")
    })
}

async fn expect_bank(ctx: &Ctx<'_>, label: &str, bank: PatternBank, pending: bool) -> Result<()> {
    for (dev, state) in ctx.read_fpga_state().await?.iter().enumerate() {
        println!(
            "  {} {label} device[{dev}]: bank={:?} pending={} (expected bank={bank:?} pending={pending})",
            verdict(
                state.current_pattern_bank() == bank
                    && state.is_pattern_transition_pending() == pending
            ),
            state.current_pattern_bank(),
            state.is_pattern_transition_pending(),
        );
    }
    Ok(())
}

async fn switch_onto_infinite(
    ctx: &Ctx<'_>,
    label: &str,
    mode: TransitionMode,
    index0: Duration,
) -> Result<()> {
    let period = ULTRASOUND_PERIOD.as_nanos() as f64;
    let cycle = (ULTRASOUND_PERIOD * 40).as_nanos() as f64;
    let index0 = index0.as_nanos() as f64;
    let scope = ctx.scope()?;
    let window = Duration::from_millis(10);
    scope.arm(window, Some(0))?;
    tokio::time::sleep(Duration::from_millis(10)).await;
    println!("-- {label} onto the infinite-loop bank B1");
    activate(ctx, PatternBank::B1, mode).await?;
    println!("  [OK] the firmware accepted the request");
    if !matches!(mode, TransitionMode::SyncIdx) {
        expect_bank(ctx, "before the trigger", PatternBank::B0, true).await?;
    }
    if matches!(mode, TransitionMode::Gpio(_)) {
        ctx.send(EmulateGpioIn {
            values: [true, false, false, false],
        })
        .await?;
    }
    let waves = scope.collect(window, Duration::from_secs(5)).await?;
    for dev in 0..2 {
        let (bank, index1) = (&waves[2 * dev].rises, &waves[2 * dev + 1].rises);
        println!(
            "  {} {}: {} rising edge(s) (expected one)",
            verdict(bank.len() == 1),
            channel_name(2 * dev),
            bank.len()
        );
        let Some(&switched) = bank.first() else {
            continue;
        };
        let starts: Vec<f64> = index1.iter().map(|r| r - switched).collect();
        println!(
            "  {} {}: index 1 starts {} after the switch (expected {index0:.0} ns)",
            verdict(starts.first().is_some_and(|s| (s - index0).abs() < period)),
            channel_name(2 * dev + 1),
            starts
                .first()
                .map_or_else(|| "never".to_string(), |s| format!("{s:.0} ns"))
        );
        println!(
            "  {} {}: index 1 starts {} times, every {cycle:.0} ns (expected at least 3)",
            verdict(
                starts.len() >= 3
                    && starts
                        .windows(2)
                        .all(|w| (w[1] - w[0] - cycle).abs() < period)
            ),
            channel_name(2 * dev + 1),
            starts.len()
        );
    }
    if !matches!(mode, TransitionMode::Gpio(_)) {
        let offset = waves[0]
            .rises
            .first()
            .zip(waves[2].rises.first())
            .map(|(a, b)| b - a);
        println!(
            "  {} {} -> {}: {} (expected 0 ns)",
            verdict(offset.is_some_and(|o| o.abs() < 100.0)),
            channel_name(0),
            channel_name(2),
            offset.map_or_else(|| "no edges".to_string(), |o| format!("{o:.0} ns"))
        );
    }
    Ok(())
}

pub(crate) async fn run(ctx: &Ctx<'_>) -> Result<()> {
    let sample = ULTRASOUND_PERIOD * 10;
    let quiet = buffers(ctx.geometry, Intensity::MIN);
    ctx.send(SetSilencer::disable()).await?;
    ctx.send(EmulateGpioIn { values: [false; 4] }).await?;
    write_pattern_bank(ctx, PatternBank::B0, &quiet).await?;
    ctx.send(ActivatePatternBank {
        bank: PatternBank::B0,
        transition_mode: TransitionMode::Immediate,
    })
    .await?;
    write_pattern_stm_bank(
        ctx,
        PatternBank::B1,
        SamplingConfig::new(NonZeroU16::new(10).unwrap()),
        &vec![quiet; 4],
        LoopBehavior::Infinite,
    )
    .await?;
    ctx.send(SetGpioOut {
        outputs: [
            GpioOut::PatternBank,
            GpioOut::PatternIdx(1),
            GpioOut::Off,
            GpioOut::Off,
        ],
    })
    .await?;

    switch_onto_infinite(ctx, "SyncIdx", TransitionMode::SyncIdx, sample).await?;
    activate(ctx, PatternBank::B0, TransitionMode::SyncIdx).await?;
    expect_bank(
        ctx,
        "SyncIdx back onto the one-entry bank B0 fires at once",
        PatternBank::B0,
        false,
    )
    .await?;

    let sample_ns = u64::try_from(sample.as_nanos())?;
    let at = (ctx.client.device_time_now()? + Duration::from_secs(1))
        .sys_time()
        .next_multiple_of(sample_ns)
        + sample_ns / 2;
    switch_onto_infinite(
        ctx,
        "SysTime (mid-sample)",
        TransitionMode::SysTime {
            time: SysTime::from_nanos(at),
        },
        sample / 2,
    )
    .await?;
    ctx.send(ActivatePatternBank {
        bank: PatternBank::B0,
        transition_mode: TransitionMode::Immediate,
    })
    .await?;

    switch_onto_infinite(ctx, "GPIO", TransitionMode::Gpio(GpioIn::I0), sample).await?;
    activate(ctx, PatternBank::B0, TransitionMode::Gpio(GpioIn::I0)).await?;
    expect_bank(
        ctx,
        "GPIO back onto the one-entry bank B0 with the pin held high fires at once",
        PatternBank::B0,
        false,
    )
    .await?;

    ctx.send(EmulateGpioIn { values: [false; 4] }).await?;
    ctx.send(SetGpioOut {
        outputs: [GpioOut::Off; 4],
    })
    .await
}
