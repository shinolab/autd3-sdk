#![no_std]
#![no_main]

extern crate alloc;

use alloc::boxed::Box;
use core::f32::consts::PI;
use core::future::Future;
use core::net::{Ipv6Addr, SocketAddr, SocketAddrV6};
use core::task::{Context, Poll, Waker};

use autd3_rs::commands::{Clear, Pattern, Synchronize};
use autd3_rs::geometry::{Autd3, Geometry, Point3};
use autd3_rs::params::ULTRASOUND_FREQ_HZ;
use autd3_rs::udp::PORT;
use autd3_rs::units::rad;
use autd3_rs::value::{Intensity, Phase};
use autd3_rs::{Controller, Transport};
use defmt::{Display2Format, info, warn};
use embassy_executor::Spawner;
use embassy_net::udp::{PacketMetadata, RecvError, SendError, UdpSocket};
use embassy_net::{Ipv6Cidr, StackResources, StaticConfigV6};
use embassy_stm32::eth::{self, Ethernet, GenericPhy, PacketQueue, Sma};
use embassy_stm32::peripherals::{ETH, ETH_SMA};
use embassy_stm32::time::Hertz;
use embassy_stm32::{Config, bind_interrupts};
use embassy_time::{Duration, Instant, TICK_HZ, Timer, with_timeout};
use embedded_alloc::LlffHeap;
use static_cell::StaticCell;
use {defmt_rtt as _, panic_probe as _};

const NUM_DEVICES: usize = 1;
const HEAP_BYTES: usize = 64 * 1024;

#[global_allocator]
static HEAP: LlffHeap = LlffHeap::empty();

bind_interrupts!(struct Irqs {
    ETH => eth::InterruptHandler;
});

type Device = Ethernet<'static, ETH, GenericPhy<Sma<'static, ETH_SMA>>>;

#[derive(Debug)]
struct NetError(&'static str);

impl core::fmt::Display for NetError {
    fn fmt(&self, f: &mut core::fmt::Formatter<'_>) -> core::fmt::Result {
        f.write_str(self.0)
    }
}

impl core::error::Error for NetError {}

struct EmbassyNetTransport {
    socket: UdpSocket<'static>,
}

impl Transport for EmbassyNetTransport {
    type Instant = Instant;
    type Error = NetError;

    fn now(&self) -> Instant {
        Instant::now()
    }

    fn signed_nanos_between(earlier: Instant, later: Instant) -> i128 {
        (i128::from(later.as_ticks()) - i128::from(earlier.as_ticks())) * 1_000_000_000
            / i128::from(TICK_HZ)
    }

    fn after(instant: Instant, duration: core::time::Duration) -> Instant {
        Duration::try_from(duration)
            .ok()
            .and_then(|duration| instant.checked_add(duration))
            .unwrap_or(Instant::MAX)
    }

    fn sleep_until(&self, deadline: Instant) -> impl Future<Output = ()> {
        Timer::at(deadline)
    }

    fn all_devices_dst(&self) -> SocketAddrV6 {
        SocketAddrV6::new(Ipv6Addr::new(0xff02, 0, 0, 0, 0, 0, 0, 1), PORT, 0, 0)
    }

    async fn send_to(&self, dst: SocketAddrV6, datagram: &[u8]) -> Result<(), NetError> {
        self.socket.send_to(datagram, dst).await.map_err(|e| {
            NetError(match e {
                SendError::NoRoute => "no route",
                SendError::SocketNotBound => "socket not bound",
                SendError::PacketTooLarge => "packet too large",
            })
        })
    }

    fn try_recv_from(
        &self,
        buf: &mut [u8],
    ) -> Result<Option<(usize, SocketAddrV6, Instant)>, NetError> {
        let mut cx = Context::from_waker(Waker::noop());
        loop {
            match self.socket.poll_recv_from(buf, &mut cx) {
                Poll::Ready(Ok((len, meta))) => {
                    if let SocketAddr::V6(src) = meta.endpoint.into() {
                        return Ok(Some((len, src, Instant::now())));
                    }
                }
                Poll::Ready(Err(RecvError::Truncated)) => {}
                Poll::Pending => return Ok(None),
            }
        }
    }

    async fn readable(&self) -> Result<(), NetError> {
        self.socket.wait_recv_ready().await;
        Ok(())
    }
}

#[embassy_executor::task]
async fn heartbeat_task(controller: &'static Controller<EmbassyNetTransport, NUM_DEVICES>) -> ! {
    loop {
        Timer::after_secs(1).await;
        if let Err(e) = controller.send_heartbeat().await {
            warn!("sending a heartbeat failed: {}", Display2Format(&e));
        }
    }
}

#[embassy_executor::task]
async fn net_task(mut runner: embassy_net::Runner<'static, Device>) -> ! {
    runner.run().await
}

fn link_local(mac: [u8; 6]) -> Ipv6Addr {
    Ipv6Addr::new(
        0xfe80,
        0,
        0,
        0,
        u16::from_be_bytes([mac[0] ^ 0x02, mac[1]]),
        u16::from_be_bytes([mac[2], 0xff]),
        u16::from_be_bytes([0xfe, mac[3]]),
        u16::from_be_bytes([mac[4], mac[5]]),
    )
}

#[embassy_executor::main]
async fn main(spawner: Spawner) {
    unsafe {
        embedded_alloc::init!(HEAP, HEAP_BYTES);
    }

    let mut config = Config::default();
    {
        use embassy_stm32::rcc::*;
        config.rcc.hse = Some(Hse {
            freq: Hertz(8_000_000),
            mode: HseMode::Bypass,
        });
        config.rcc.pll_src = PllSource::HSE;
        config.rcc.pll = Some(Pll {
            prediv: PllPreDiv::DIV4,
            mul: PllMul::MUL168,
            divp: Some(PllPDiv::DIV2),
            divq: Some(PllQDiv::DIV7),
            divr: None,
        });
        config.rcc.ahb_pre = AHBPrescaler::DIV1;
        config.rcc.apb1_pre = APBPrescaler::DIV4;
        config.rcc.apb2_pre = APBPrescaler::DIV2;
        config.rcc.sys = Sysclk::PLL1_P;
    }
    let p = embassy_stm32::init(config);

    let uid = embassy_stm32::uid::uid();
    let mac = [0x02, uid[0], uid[2], uid[4], uid[6], uid[8]];
    let seed = u64::from_le_bytes([
        uid[0], uid[1], uid[2], uid[3], uid[4], uid[5], uid[6], uid[7],
    ]);

    static PACKETS: StaticCell<PacketQueue<4, 4>> = StaticCell::new();
    let device = Ethernet::new(
        PACKETS.init(PacketQueue::<4, 4>::new()),
        p.ETH,
        Irqs,
        p.PA1,
        p.PA7,
        p.PC4,
        p.PC5,
        p.PG13,
        p.PB13,
        p.PG11,
        mac,
        p.ETH_SMA,
        p.PA2,
        p.PC1,
    );

    let address = link_local(mac);
    let net_config = embassy_net::Config::ipv6_static(StaticConfigV6 {
        address: Ipv6Cidr::new(address, 64),
        gateway: None,
        dns_servers: Default::default(),
    });
    static RESOURCES: StaticCell<StackResources<2>> = StaticCell::new();
    let (stack, runner) = embassy_net::new(
        device,
        net_config,
        RESOURCES.init(StackResources::new()),
        seed,
    );
    spawner.spawn(net_task(runner).unwrap());

    info!("waiting for the link ({})", Display2Format(&address));
    stack.wait_link_up().await;
    stack.wait_config_up().await;
    info!("link up");

    static RX_META: StaticCell<[PacketMetadata; 16]> = StaticCell::new();
    static RX_BUF: StaticCell<[u8; 4096]> = StaticCell::new();
    static TX_META: StaticCell<[PacketMetadata; 16]> = StaticCell::new();
    static TX_BUF: StaticCell<[u8; 8192]> = StaticCell::new();
    let mut socket = UdpSocket::new(
        stack,
        RX_META.init([PacketMetadata::EMPTY; 16]),
        RX_BUF.init([0; 4096]),
        TX_META.init([PacketMetadata::EMPTY; 16]),
        TX_BUF.init([0; 8192]),
    );
    socket.bind(0).unwrap();

    let geometry = Geometry::new([Autd3::default(); NUM_DEVICES]);
    let controller: &'static _ = match Controller::<_, NUM_DEVICES>::open_with(
        &geometry,
        EmbassyNetTransport { socket },
        true,
    )
    .await
    {
        Ok(controller) => Box::leak(Box::new(controller)),
        Err(e) => panic!("open failed: {}", Display2Format(&e)),
    };
    info!("opened {} device(s)", controller.num_devices());

    match with_timeout(Duration::from_secs(1), controller.read_firmware_version()).await {
        Ok(Ok(versions)) => {
            for (device, version) in versions.iter().enumerate() {
                info!("device {}: {}", device, Display2Format(version));
            }
        }
        Ok(Err(e)) => warn!("read_firmware_version failed: {}", Display2Format(&e)),
        Err(_) => warn!("read_firmware_version timed out"),
    }

    if let Err(e) = controller.send(Clear).await {
        panic!("Clear failed: {}", Display2Format(&e));
    }
    if let Err(e) = controller.send(Synchronize).await {
        panic!("Synchronize failed: {}", Display2Format(&e));
    }
    spawner.spawn(heartbeat_task(controller).unwrap());

    let wavelength_mm = 340e3 / ULTRASOUND_FREQ_HZ as f32;
    let center = geometry.center();
    let mut phases = geometry.phase_buffer();
    let mut step = 0u32;
    loop {
        let theta = (step % 100) as f32 / 100.0 * 2. * PI;
        let target = Point3::new(
            center.x + 30.0 * libm::cosf(theta),
            center.y + 30.0 * libm::sinf(theta),
            center.z + 150.0,
        );
        for (slot, device) in phases.iter_mut().zip(geometry.iter()) {
            for (phase, &position) in slot.iter_mut().zip(device.positions()) {
                let distance_mm = (position - target).norm();
                *phase = Phase::from(-distance_mm / wavelength_mm * 2. * PI * rad);
            }
        }
        if let Err(e) = controller.send(Pattern::new(&phases, Intensity::MAX)).await {
            warn!("sending the pattern failed: {}", Display2Format(&e));
        }
        step = step.wrapping_add(1);
        Timer::after_millis(10).await;
    }
}
