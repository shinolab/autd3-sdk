mod enumerate;
#[cfg(feature = "std")]
mod iface_probe;

#[cfg(feature = "std")]
use autd3_rs_core::MAX_DEVICES;

use crate::transport::Transport;
use crate::udp::{Channel, UdpError};
#[cfg(feature = "std")]
use crate::udp::{TokioUdpTransport, TransportOption};

use super::device_clock::DeviceClock;

use enumerate::bring_up;

fn check_device_count(num_devices: usize, max: usize) -> Result<(), UdpError> {
    if !(1..=max).contains(&num_devices) {
        return Err(UdpError::InvalidDeviceCount { num_devices, max });
    }
    Ok(())
}

#[cfg(feature = "std")]
pub(crate) async fn open_udp(
    option: &TransportOption,
    num_devices: usize,
) -> Result<TokioUdpTransport, UdpError> {
    check_device_count(num_devices, MAX_DEVICES)?;
    let target = iface_probe::resolve(&option.iface).await?;
    Ok(TokioUdpTransport::open(
        target.all_devices_dst,
        target.scope_id,
        option.send_buffer_bytes,
    )
    .await?)
}

pub(crate) async fn open<T: Transport>(
    mut channel: Channel<T>,
    sync_on_open: bool,
    num_devices: usize,
    max_devices: usize,
    device_clock: &mut DeviceClock<T>,
) -> Result<Channel<T>, UdpError> {
    check_device_count(num_devices, max_devices)?;
    let device_addrs = bring_up(&channel, sync_on_open, num_devices, device_clock).await?;
    channel.attach_devices(device_addrs);
    Ok(channel)
}
