use std::time::Duration;

use anyhow::Result;

use autd3_rs::commands::{Distribution, GpioOut, SetGpioOut, Synchronize};
use autd3_rs::protocol::Cmd;
use autd3_rs::units::kHz;
use autd3_rs::value::UltrasoundFreq;
use autd3_rs::{Datagram, Frame};

use crate::Ctx;
use crate::scope::{Expect, expect};

async fn switch_to(ctx: &Ctx<'_>, freq: UltrasoundFreq) -> Result<()> {
    let mut datagram = Datagram::no_payload(Cmd::SetUltrasoundFreq);
    datagram.payload[..2].copy_from_slice(&freq.ticks_per_ms().to_le_bytes());
    datagram.payload_len = 2;
    ctx.send_frame(Frame::new(Distribution::Broadcast, &[datagram]))
        .await?;
    ctx.send(Synchronize).await?;
    tokio::time::sleep(Duration::from_secs(3)).await;
    expect(
        ctx,
        &format!(
            "GPIO[0] runs at {:?} and is synchronised across every device",
            freq.freq()
        ),
        [
            Some(Expect::Clock(freq.period())),
            None,
            Some(Expect::Clock(freq.period())),
            None,
        ],
        &[(0, 2, Duration::ZERO)],
    )
    .await
}

pub(crate) async fn run(ctx: &Ctx<'_>) -> Result<()> {
    ctx.send(SetGpioOut {
        outputs: [
            GpioOut::BaseSignal,
            GpioOut::Off,
            GpioOut::Off,
            GpioOut::Off,
        ],
    })
    .await?;
    let changed = async {
        for freq in [39 * kHz, 41 * kHz, 39.6 * kHz] {
            switch_to(ctx, UltrasoundFreq::new(freq)?).await?;
        }
        anyhow::Ok(())
    }
    .await;
    let restored = switch_to(ctx, UltrasoundFreq::DEFAULT).await;
    ctx.send(SetGpioOut {
        outputs: [GpioOut::Off; 4],
    })
    .await?;
    changed.and(restored)
}
