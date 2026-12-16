use std::cell::{Cell, RefCell};
use std::collections::VecDeque;
use std::future::{Future, poll_fn, ready};
use std::net::{Ipv6Addr, SocketAddrV6};
use std::pin::pin;
use std::task::{Context, Poll, Waker};
use std::time::Duration;

use autd3_cpu_wire::payload::Telemetry;
use autd3_cpu_wire::udp::{Flags, FrameReply, Header, Kind, PORT, Status, UnitInfo};
use autd3_rs::commands::Nop;
use autd3_rs::geometry::{Autd3, Geometry};
use autd3_rs::protocol::DeviceErrorCode;
#[cfg(feature = "dynamic-freq")]
use autd3_rs::value::UltrasoundFreq;
use autd3_rs::{Controller, Error, Transport, UdpError};
use zerocopy::little_endian::{I32, U64};
use zerocopy::{FromBytes, IntoBytes};

const DEVICE: SocketAddrV6 =
    SocketAddrV6::new(Ipv6Addr::new(0xfe80, 0, 0, 0, 0, 0, 0, 1), PORT, 0, 0);

#[derive(Default)]
struct OneDeviceLoopback {
    now_ns: Cell<u64>,
    replies: RefCell<VecDeque<Vec<u8>>>,
    frame_status: u8,
}

impl Transport for OneDeviceLoopback {
    type Instant = u64;
    type Error = std::convert::Infallible;

    fn now(&self) -> u64 {
        self.now_ns.get()
    }

    fn signed_nanos_between(earlier: u64, later: u64) -> i128 {
        i128::from(later) - i128::from(earlier)
    }

    fn after(instant: u64, duration: Duration) -> u64 {
        instant + u64::try_from(duration.as_nanos()).unwrap()
    }

    fn sleep_until(&self, deadline: u64) -> impl Future<Output = ()> {
        self.now_ns.set(self.now_ns.get().max(deadline));
        ready(())
    }

    fn all_devices_dst(&self) -> SocketAddrV6 {
        SocketAddrV6::new(Ipv6Addr::new(0xff02, 0, 0, 0, 0, 0, 0, 1), PORT, 0, 0)
    }

    fn send_to(
        &self,
        _dst: SocketAddrV6,
        datagram: &[u8],
    ) -> impl Future<Output = Result<(), Self::Error>> {
        let (header, _) = Header::read_from_prefix(datagram).unwrap();
        let body = if [Kind::Frame, Kind::Heartbeat]
            .map(Kind::as_u8)
            .contains(&header.kind)
        {
            FrameReply {
                status: self.frame_status,
                flags: Flags::ASSIGNED,
                unit_id: 0,
                sys_time: U64::new(0),
                rx_sys_time: U64::new(0),
                telemetry: Telemetry::default(),
                fpga_state: 0,
            }
            .as_bytes()
            .to_vec()
        } else {
            let info = UnitInfo {
                unit_id: 0,
                flags: Flags::ASSIGNED | Flags::PTP_LOCKED | Flags::SYNC_READY,
                ptp_offset_ns: I32::new(0),
            };
            [&[Status::Ok.as_u8()], info.as_bytes()].concat()
        };
        self.replies
            .borrow_mut()
            .push_back([header.as_bytes(), &body].concat());
        ready(Ok(()))
    }

    fn try_recv_from(
        &self,
        buf: &mut [u8],
    ) -> Result<Option<(usize, SocketAddrV6, u64)>, Self::Error> {
        Ok(self.replies.borrow_mut().pop_front().map(|reply| {
            buf[..reply.len()].copy_from_slice(&reply);
            (reply.len(), DEVICE, self.now_ns.get())
        }))
    }

    async fn readable(&self) -> Result<(), Self::Error> {
        poll_fn(|_| {
            if self.replies.borrow().is_empty() {
                Poll::Pending
            } else {
                Poll::Ready(Ok(()))
            }
        })
        .await
    }
}

fn run_to_completion<F: Future>(future: F) -> F::Output {
    let mut future = pin!(future);
    let mut cx = Context::from_waker(Waker::noop());
    for _ in 0..1000 {
        if let Poll::Ready(output) = future.as_mut().poll(&mut cx) {
            return output;
        }
    }
    panic!("the future made no progress without a runtime");
}

#[cfg(not(feature = "dynamic-freq"))]
fn open(
    geometry: &Geometry,
    transport: OneDeviceLoopback,
) -> impl Future<Output = Result<Controller<OneDeviceLoopback, 1>, Error>> + '_ {
    Controller::open_with(geometry, transport, true)
}

#[cfg(feature = "dynamic-freq")]
fn open(
    geometry: &Geometry,
    transport: OneDeviceLoopback,
) -> impl Future<Output = Result<Controller<OneDeviceLoopback, 1>, Error>> + '_ {
    Controller::open_with(geometry, transport, true, UltrasoundFreq::DEFAULT)
}

#[test]
fn a_controller_runs_on_a_user_transport_without_a_runtime() {
    let geometry = Geometry::new([Autd3::default()]);

    let controller = run_to_completion(open(&geometry, OneDeviceLoopback::default())).unwrap();
    run_to_completion(controller.send(Nop)).unwrap();

    assert!(controller.device_time_now().is_ok());
}

#[test]
fn opening_more_devices_than_the_capacity_is_rejected() {
    let geometry = Geometry::new([Autd3::default(), Autd3::default()]);

    let opened = run_to_completion(open(&geometry, OneDeviceLoopback::default()));

    assert!(matches!(
        opened,
        Err(Error::Network(UdpError::InvalidDeviceCount {
            num_devices: 2,
            max: 1
        }))
    ));
}

fn old_firmware() -> OneDeviceLoopback {
    OneDeviceLoopback {
        frame_status: DeviceErrorCode::UnknownCmd.as_u8(),
        ..OneDeviceLoopback::default()
    }
}

#[test]
fn a_device_without_the_frequency_command_opens_at_the_default_frequency() {
    let geometry = Geometry::new([Autd3::default()]);

    assert!(run_to_completion(open(&geometry, old_firmware())).is_ok());
}

#[cfg(feature = "dynamic-freq")]
#[test]
fn a_device_without_the_frequency_command_rejects_another_frequency() {
    let geometry = Geometry::new([Autd3::default()]);

    assert!(matches!(
        run_to_completion(Controller::<_, 1>::open_with(
            &geometry,
            old_firmware(),
            true,
            UltrasoundFreq::from_ticks_per_ms(20278).unwrap(),
        )),
        Err(Error::DeviceError {
            device: 0,
            code: 0x01
        })
    ));
}
