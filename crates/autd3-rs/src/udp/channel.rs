use alloc::vec::Vec;
use core::net::SocketAddrV6;
use core::time::Duration;

use autd3_cpu_wire::FRAME_BYTES_MAX;
use autd3_cpu_wire::udp::{Header, Kind};
use zerocopy::{FromBytes, IntoBytes};

use crate::transport::{Transport, TransportError};

use super::{ControlResponse, DeviceReply, UdpError};

pub(crate) const RECV_BUFFER_BYTES: usize = 2048;

pub(crate) fn same_endpoint(a: SocketAddrV6, b: SocketAddrV6) -> bool {
    a.ip() == b.ip() && a.port() == b.port()
}

pub(crate) struct Channel<T> {
    transport: T,
    device_addrs: Vec<SocketAddrV6>,
}

impl<T: Transport> Channel<T> {
    pub(crate) fn new(transport: T) -> Self {
        Self {
            transport,
            device_addrs: Vec::new(),
        }
    }

    pub(crate) fn transport(&self) -> &T {
        &self.transport
    }

    pub(crate) fn attach_devices(&mut self, device_addrs: Vec<SocketAddrV6>) {
        self.device_addrs = device_addrs;
    }

    #[must_use]
    pub(crate) fn num_devices(&self) -> usize {
        self.device_addrs.len()
    }

    pub(crate) fn all_devices_dst(&self) -> SocketAddrV6 {
        self.transport.all_devices_dst()
    }

    pub(crate) async fn send_to_device(
        &self,
        device: usize,
        kind: Kind,
        msg_id: u16,
        body: [&[u8]; 2],
    ) -> Result<(), TransportError> {
        self.send(self.device_addrs[device], kind, msg_id, body)
            .await
    }

    pub(crate) async fn send(
        &self,
        dst: SocketAddrV6,
        kind: Kind,
        msg_id: u16,
        body: [&[u8]; 2],
    ) -> Result<(), TransportError> {
        let header = Header::new(kind, msg_id);
        let mut datagram = [0; size_of::<Header>() + FRAME_BYTES_MAX];
        let mut len = 0;
        for part in [header.as_bytes(), body[0], body[1]] {
            datagram[len..len + part.len()].copy_from_slice(part);
            len += part.len();
        }
        Ok(self.transport.send_to(dst, &datagram[..len]).await?)
    }

    pub(crate) async fn recv_from_device(
        &self,
    ) -> Result<(DeviceReply, T::Instant), TransportError> {
        loop {
            if let Some(reply) = self.try_recv_from_device()? {
                return Ok(reply);
            }
            self.transport.readable().await?;
        }
    }

    #[cfg(test)]
    pub(crate) async fn readable(&self) -> Result<(), TransportError> {
        Ok(self.transport.readable().await?)
    }

    fn try_recv_datagram(
        &self,
        buf: &mut [u8; RECV_BUFFER_BYTES],
    ) -> Result<Option<(usize, SocketAddrV6, T::Instant)>, TransportError> {
        loop {
            match self.transport.try_recv_from(buf)? {
                Some((len, src, _)) if len >= RECV_BUFFER_BYTES => {
                    tracing::debug!(%src, "dropped a datagram that does not fit the receive buffer");
                }
                received => return Ok(received),
            }
        }
    }

    pub(crate) fn try_recv_from_device(
        &self,
    ) -> Result<Option<(DeviceReply, T::Instant)>, TransportError> {
        let mut buf = [0; RECV_BUFFER_BYTES];
        while let Some((len, src, received_at)) = self.try_recv_datagram(&mut buf)? {
            let Some(device) = self
                .device_addrs
                .iter()
                .position(|&addr| same_endpoint(addr, src))
            else {
                continue;
            };
            let Ok((header, body)) = Header::read_from_prefix(&buf[..len]) else {
                continue;
            };
            if let Some(parsed) = DeviceReply::parse(device, header, body) {
                return Ok(Some((parsed, received_at)));
            }
        }
        Ok(None)
    }

    pub(crate) async fn collect_responses(
        &self,
        kind: Kind,
        msg_id: u16,
        wait: Duration,
        max_responses: Option<usize>,
    ) -> Result<Vec<ControlResponse>, UdpError> {
        let deadline = T::after(self.transport.now(), wait);
        let mut responses = Vec::new();
        let mut buf = [0; RECV_BUFFER_BYTES];
        while max_responses.is_none_or(|n| responses.len() < n) {
            let Some((len, src, _)) = self.try_recv_datagram(&mut buf)? else {
                if self
                    .transport
                    .readable_until(deadline)
                    .await
                    .map_err(TransportError::from)?
                {
                    continue;
                }
                return Ok(responses);
            };
            let Ok((header, body)) = Header::read_from_prefix(&buf[..len]) else {
                continue;
            };
            if let Some(response) = ControlResponse::parse(src, header, body, kind, msg_id)? {
                responses.push(response);
            }
        }
        Ok(responses)
    }
}

#[cfg(test)]
mod tests {
    use std::net::{Ipv6Addr, SocketAddr};

    use super::super::TokioUdpTransport;
    use super::*;

    #[tokio::test]
    async fn a_full_size_datagram_is_the_header_followed_by_both_body_parts() {
        let receiver =
            std::net::UdpSocket::bind(SocketAddrV6::new(Ipv6Addr::LOCALHOST, 0, 0, 0)).unwrap();
        let SocketAddr::V6(dst) = receiver.local_addr().unwrap() else {
            panic!("the receiver is bound to an IPv6 address");
        };
        let channel = Channel::new(TokioUdpTransport::open(dst, None, None).await.unwrap());
        let first = [1; 6];
        let second = [2; FRAME_BYTES_MAX - 6];

        channel
            .send(dst, Kind::Frame, 0x1234, [&first, &second])
            .await
            .unwrap();

        let mut buf = [0; RECV_BUFFER_BYTES];
        let (len, _) = receiver.recv_from(&mut buf).unwrap();
        let header = Header::new(Kind::Frame, 0x1234);
        let expected = [header.as_bytes(), &first, &second].concat();
        assert_eq!(&buf[..len], expected);
    }

    #[tokio::test]
    async fn an_unreachable_device_does_not_fail_the_send_to_the_next_device() {
        let bind_localhost = || {
            let socket =
                std::net::UdpSocket::bind(SocketAddrV6::new(Ipv6Addr::LOCALHOST, 0, 0, 0)).unwrap();
            let SocketAddr::V6(addr) = socket.local_addr().unwrap() else {
                panic!("the socket is bound to an IPv6 address");
            };
            (socket, addr)
        };
        let (closed, closed_addr) = bind_localhost();
        drop(closed);
        let (receiver, receiver_addr) = bind_localhost();
        let mut channel = Channel::new(
            TokioUdpTransport::open(receiver_addr, None, None)
                .await
                .unwrap(),
        );
        channel.attach_devices(vec![closed_addr, receiver_addr]);

        for device in 0..2 {
            channel
                .send_to_device(device, Kind::Heartbeat, 1, [&[], &[]])
                .await
                .unwrap();
        }

        let mut buf = [0; RECV_BUFFER_BYTES];
        let (len, _) = receiver.recv_from(&mut buf).unwrap();
        assert_eq!(&buf[..len], Header::new(Kind::Heartbeat, 1).as_bytes());
    }
}
