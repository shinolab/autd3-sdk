use anyhow::Result;

use autd3_rs::commands::{GpioOut, PWE_TABLE_SIZE, SetGpioOut, SetPulseWidthTable};
use autd3_rs::value::{Intensity, PulseWidth, SamplingConfig};
use autd3_rs_modulation::{constant, modulation_buffer};

use crate::Ctx;
use crate::cases::pattern_util::{Buffers, buffers, send_pattern_mod};
use crate::scope::{Expect, expect};

fn drive_pair(ctx: &Ctx<'_>, dev0: (u8, u8), other: (u8, u8)) -> Buffers {
    let (phases, mut intensities) = buffers(ctx.geometry, Intensity::MIN);
    for (d, _dev) in ctx.geometry.iter().enumerate() {
        let (a, b) = if d == 0 { dev0 } else { other };
        intensities[d][0] = Intensity(a);
        intensities[d][248] = Intensity(b);
    }
    (phases, intensities)
}

pub(crate) async fn run(ctx: &Ctx<'_>) -> Result<()> {
    ctx.send(SetGpioOut {
        outputs: [
            GpioOut::PwmOut(0),
            GpioOut::PwmOut(248),
            GpioOut::Off,
            GpioOut::Off,
        ],
    })
    .await?;

    let mut static_ff = modulation_buffer();
    constant(0xFF, &mut static_ff);

    let mut table = [PulseWidth::from_duty(0.5)?; PWE_TABLE_SIZE];
    table[0] = PulseWidth::from_duty(6.25 / 100.0)?;
    table[1] = PulseWidth::from_duty(12.5 / 100.0)?;
    table[2] = PulseWidth::from_duty(18.75 / 100.0)?;
    table[3] = PulseWidth::from_duty(25.0 / 100.0)?;
    ctx.send(SetPulseWidthTable { table }).await?;

    let em = drive_pair(ctx, (0, 1), (2, 3));
    send_pattern_mod(ctx, &em, &static_ff, SamplingConfig::FREQ_4K).await?;
    expect(
        ctx,
        "Device 0 GPIO[0]/GPIO[1] and device 1 GPIO[0]/GPIO[1] show duty cycles of \
         6.25%, 12.5%, 18.75%, 25% respectively",
        [
            Some(Expect::Square(0.0625)),
            Some(Expect::Square(0.125)),
            Some(Expect::Square(0.1875)),
            Some(Expect::Square(0.25)),
        ],
        &[],
    )
    .await?;

    ctx.send(SetPulseWidthTable {
        table: SetPulseWidthTable::empty_table(),
    })
    .await?;
    let full = buffers(ctx.geometry, Intensity::MAX);
    send_pattern_mod(ctx, &full, &static_ff, SamplingConfig::FREQ_4K).await?;
    expect(
        ctx,
        "No output is present on GPIO[0] or GPIO[1] of any device",
        [Some(Expect::Low); 4],
        &[],
    )
    .await?;

    ctx.send(SetPulseWidthTable::default()).await?;
    let em = drive_pair(ctx, (0xFF, 0x00), (0xFF, 0x00));
    send_pattern_mod(ctx, &em, &static_ff, SamplingConfig::FREQ_4K).await?;
    expect(
        ctx,
        "GPIO[0] and GPIO[1] show duty cycles of 50% and 0% respectively",
        [
            Some(Expect::Square(0.5)),
            Some(Expect::Low),
            Some(Expect::Square(0.5)),
            Some(Expect::Low),
        ],
        &[],
    )
    .await?;
    Ok(())
}
