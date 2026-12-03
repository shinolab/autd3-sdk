use std::io;
use std::net::{Ipv6Addr, SocketAddr, SocketAddrV6};
use std::num::NonZeroUsize;
use std::time::{Duration, Instant};

use socket2::{Domain, Protocol, Socket, Type};
use tokio::net::UdpSocket;

use crate::transport::Transport;

use super::net::Stamping;

pub struct TokioUdpTransport {
    socket: UdpSocket,
    all_devices_dst: SocketAddrV6,
    opened_at: Instant,
    stamping: Stamping,
}

impl TokioUdpTransport {
    pub(crate) async fn open(
        all_devices_dst: SocketAddrV6,
        scope_id: Option<u32>,
        send_buffer_bytes: Option<NonZeroUsize>,
    ) -> io::Result<Self> {
        let socket = Socket::new(Domain::IPV6, Type::DGRAM, Some(Protocol::UDP))?;
        socket.set_only_v6(true)?;
        if let Some(scope_id) = scope_id {
            socket.set_multicast_if_v6(scope_id)?;
        }
        socket.set_multicast_hops_v6(1)?;
        socket.bind(&SocketAddrV6::new(Ipv6Addr::UNSPECIFIED, 0, 0, 0).into())?;
        socket.set_nonblocking(true)?;
        let stamping = Stamping::open(&socket)?;
        if let Some(bytes) = send_buffer_bytes {
            socket.set_send_buffer_size(bytes.get())?;
            tracing::debug!(
                requested = bytes,
                granted = socket.send_buffer_size()?,
                "send buffer set"
            );
        }
        let socket: std::net::UdpSocket = socket.into();
        let socket = UdpSocket::from_std(socket)?;
        socket.writable().await?;
        Ok(Self {
            socket,
            all_devices_dst,
            opened_at: Instant::now(),
            stamping,
        })
    }

    fn try_send(&self, dst: SocketAddrV6, datagram: &[u8]) -> io::Result<()> {
        let mut pending_error_of_earlier_datagram_consumed = false;
        loop {
            match self.socket.try_send_to(datagram, dst.into()) {
                Ok(_) => return Ok(()),
                Err(e) if e.kind() == io::ErrorKind::Interrupted => {}
                Err(e)
                    if e.kind() != io::ErrorKind::WouldBlock
                        && !pending_error_of_earlier_datagram_consumed =>
                {
                    pending_error_of_earlier_datagram_consumed = true;
                }
                Err(e) => return Err(e),
            }
        }
    }
}

impl Transport for TokioUdpTransport {
    type Instant = Instant;
    type Error = io::Error;

    fn now(&self) -> Instant {
        Instant::now()
    }

    fn signed_nanos_between(earlier: Instant, later: Instant) -> i128 {
        let ns = |d: Duration| i128::try_from(d.as_nanos()).unwrap_or(i128::MAX);
        match later.checked_duration_since(earlier) {
            Some(after) => ns(after),
            None => -ns(earlier.duration_since(later)),
        }
    }

    fn after(instant: Instant, duration: Duration) -> Instant {
        instant + duration
    }

    async fn sleep_until(&self, deadline: Instant) {
        tokio::time::sleep_until(deadline.into()).await;
    }

    fn all_devices_dst(&self) -> SocketAddrV6 {
        self.all_devices_dst
    }

    async fn send_to(&self, dst: SocketAddrV6, datagram: &[u8]) -> Result<(), io::Error> {
        loop {
            match self.try_send(dst, datagram) {
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => self.socket.writable().await?,
                sent => return sent,
            }
        }
    }

    fn try_recv_from(
        &self,
        buf: &mut [u8],
    ) -> Result<Option<(usize, SocketAddrV6, Instant)>, io::Error> {
        loop {
            match Stamping::try_recv(&self.stamping, &self.socket, buf, self.opened_at) {
                Ok((len, SocketAddr::V6(src), received_at)) => {
                    return Ok(Some((len, src, received_at)));
                }
                Ok(_) => {}
                Err(e) if e.kind() == io::ErrorKind::Interrupted => {}
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => return Ok(None),
                Err(e) if cfg!(windows) && e.raw_os_error() == Some(10040) => {
                    tracing::debug!("dropped a datagram that does not fit the receive buffer");
                }
                Err(e) => return Err(e),
            }
        }
    }

    async fn readable(&self) -> Result<(), io::Error> {
        self.socket.readable().await
    }
}
