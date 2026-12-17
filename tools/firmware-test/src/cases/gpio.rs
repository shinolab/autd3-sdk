use std::time::{Duration, Instant};

use anyhow::Result;

use autd3_rs::commands::{GpioOut, SetGpioOut, SetPulseWidthTable, each};
use autd3_rs::common::ULTRASOUND_PERIOD;
use autd3_rs::value::{Intensity, PULSE_WIDTH_PERIOD, Phase, SamplingConfig};
use autd3_rs_modulation::{constant, modulation_buffer};

use crate::Ctx;
use crate::cases::pattern_util::{buffers, send_pattern_mod};
use crate::scope::{Expect, channel_name, expect, verdict};

fn default_duty(intensity: u8) -> Expect {
    Expect::Square(
        f64::from(SetPulseWidthTable::default().table[usize::from(intensity)].pulse_width())
            / f64::from(PULSE_WIDTH_PERIOD),
    )
}

async fn send_gpio_each(ctx: &Ctx<'_>, outputs: impl Fn(usize) -> [GpioOut; 4]) -> Result<()> {
    ctx.send(each(|dev| {
        Some(SetGpioOut {
            outputs: outputs(dev.idx()),
        })
    }))
    .await
}

#[allow(clippy::too_many_lines)]
pub(crate) async fn run(ctx: &Ctx<'_>) -> Result<()> {
    let em = {
        let (mut phases, mut intensities) = buffers(ctx.geometry, Intensity::MIN);
        for (d, _dev) in ctx.geometry.iter().enumerate() {
            let (i0, p0, i248, p248) = if d == 0 {
                (0xFF, 0x00, 0x80, 0x80)
            } else {
                (0xFF, 0x80, 0x80, 0x00)
            };
            phases[d][0] = Phase(p0);
            intensities[d][0] = Intensity(i0);
            phases[d][248] = Phase(p248);
            intensities[d][248] = Intensity(i248);
        }
        (phases, intensities)
    };
    let mut static_ff = modulation_buffer();
    constant(0xFF, &mut static_ff);
    send_pattern_mod(ctx, &em, &static_ff, SamplingConfig::FREQ_4K).await?;

    ctx.send(SetGpioOut {
        outputs: [
            GpioOut::BaseSignal,
            GpioOut::Off,
            GpioOut::Off,
            GpioOut::Off,
        ],
    })
    .await?;
    expect(
        ctx,
        "GPIO[0] outputs BaseSignal and there is no output on GPIO[1]",
        [
            Some(Expect::Square(0.5)),
            Some(Expect::Low),
            Some(Expect::Square(0.5)),
            Some(Expect::Low),
        ],
        &[],
    )
    .await?;

    ctx.send(SetGpioOut {
        outputs: [
            GpioOut::BaseSignal,
            GpioOut::PwmOut(0),
            GpioOut::Off,
            GpioOut::Off,
        ],
    })
    .await?;
    expect(
        ctx,
        "GPIO[1] shows a 50% duty square wave, phase-shifted half a period between devices",
        [
            None,
            Some(default_duty(0xFF)),
            None,
            Some(default_duty(0xFF)),
        ],
        &[(1, 3, ULTRASOUND_PERIOD / 2)],
    )
    .await?;

    ctx.send(SetGpioOut {
        outputs: [
            GpioOut::BaseSignal,
            GpioOut::PwmOut(248),
            GpioOut::Off,
            GpioOut::Off,
        ],
    })
    .await?;
    expect(
        ctx,
        "GPIO[1] shows an ~17% duty square wave, phase-shifted half a period between devices",
        [
            None,
            Some(default_duty(0x80)),
            None,
            Some(default_duty(0x80)),
        ],
        &[(1, 3, ULTRASOUND_PERIOD / 2)],
    )
    .await?;

    send_gpio_each(ctx, |dev| {
        let tr = if dev == 0 { 0 } else { 248 };
        [
            GpioOut::BaseSignal,
            GpioOut::PwmOut(tr),
            GpioOut::Off,
            GpioOut::Off,
        ]
    })
    .await?;
    expect(
        ctx,
        "The GPIO[1] square waves are now phase-aligned across devices",
        [
            None,
            Some(default_duty(0xFF)),
            None,
            Some(default_duty(0x80)),
        ],
        &[(1, 3, Duration::ZERO)],
    )
    .await?;

    send_gpio_each(ctx, |dev| {
        let tr = if dev == 0 { 1 } else { 2 };
        [
            GpioOut::BaseSignal,
            GpioOut::PwmOut(tr),
            GpioOut::Off,
            GpioOut::Off,
        ]
    })
    .await?;
    expect(
        ctx,
        "There is no output on GPIO[1] of any device",
        [None, Some(Expect::Low), None, Some(Expect::Low)],
        &[],
    )
    .await?;

    let scope = ctx.scope()?;
    let window = Duration::from_micros(100);
    scope.arm(window, Some(1))?;
    let armed = Instant::now();
    let t0 = ctx.client.device_time_now()? + Duration::from_secs(2);
    send_gpio_each(ctx, |dev| {
        let at = if dev == 0 { t0 } else { t0 + ULTRASOUND_PERIOD };
        [
            GpioOut::BaseSignal,
            GpioOut::SysTimeEq(at),
            GpioOut::Off,
            GpioOut::Off,
        ]
    })
    .await?;
    let waves = scope.collect(window, Duration::from_secs(5)).await?;
    let fired = armed.elapsed();
    let (dev0, dev1) = (&waves[1].rises, &waves[3].rises);
    println!(
        "-- ~2 s later a single trigger fires on GPIO[1], offset 25 us between device 0 and the others"
    );
    println!(
        "  {} fired {fired:?} after arming (expected ~2 s)",
        verdict(Duration::from_millis(1500) < fired && fired < Duration::from_millis(2500))
    );
    println!(
        "  {} {}: {} rising edge(s), {}: {} rising edge(s) (expected one each)",
        verdict(dev0.len() == 1 && dev1.len() == 1),
        channel_name(1),
        dev0.len(),
        channel_name(3),
        dev1.len()
    );
    let offset = dev0.first().zip(dev1.first()).map(|(a, b)| b - a);
    println!(
        "  {} {} -> {}: {} (expected {ULTRASOUND_PERIOD:?})",
        verdict(offset.is_some_and(|o| (o - ULTRASOUND_PERIOD.as_nanos() as f64).abs() < 100.0)),
        channel_name(1),
        channel_name(3),
        offset.map_or_else(|| "no edges".to_string(), |o| format!("{o:.0} ns"))
    );

    ctx.send(SetGpioOut {
        outputs: [GpioOut::Off; 4],
    })
    .await?;
    Ok(())
}
