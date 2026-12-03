use autd3_cpu_wire::udp::{Flags, FrameReply, Header, Kind, PROTOCOL_VERSION};
use autd3_cpu_wire::{REPLY_DATA_BYTES_MAX, ReplyData};
use zerocopy::FromBytes;

use crate::fpga_state::FpgaState;
use crate::telemetry::Telemetry;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DeviceReply {
    pub device: usize,
    pub msg_id: u16,
    pub status: u8,
    pub flags: Flags,
    pub unit_id: u8,
    pub sys_time: u64,
    pub rx_sys_time: u64,
    pub telemetry: Telemetry,
    pub fpga_state: FpgaState,
    pub(crate) data: ReplyData,
}

impl Default for DeviceReply {
    fn default() -> Self {
        Self {
            device: 0,
            msg_id: 0,
            status: 0,
            flags: Flags::empty(),
            unit_id: 0,
            sys_time: 0,
            rx_sys_time: 0,
            telemetry: Telemetry::default(),
            fpga_state: FpgaState::default(),
            data: ReplyData::EMPTY,
        }
    }
}

impl DeviceReply {
    #[must_use]
    pub fn data(&self) -> &[u8] {
        self.data.as_slice()
    }

    #[doc(hidden)]
    pub fn set_data(&mut self, data: &[u8]) {
        self.data = ReplyData::from_slice(data);
    }

    #[must_use]
    pub(crate) fn parse(device: usize, header: Header, body: &[u8]) -> Option<Self> {
        if header.version != PROTOCOL_VERSION
            || (header.kind != Kind::Frame.as_u8() && header.kind != Kind::Heartbeat.as_u8())
        {
            return None;
        }
        let (head, data) = FrameReply::read_from_prefix(body).ok()?;
        if data.len() > REPLY_DATA_BYTES_MAX {
            return None;
        }
        Some(Self {
            device,
            msg_id: header.msg_id.get(),
            status: head.status,
            flags: head.flags,
            unit_id: head.unit_id,
            sys_time: head.sys_time.get(),
            rx_sys_time: head.rx_sys_time.get(),
            telemetry: Telemetry::from_wire(head.telemetry),
            fpga_state: FpgaState(head.fpga_state),
            data: ReplyData::from_slice(data),
        })
    }
}

#[cfg(test)]
mod tests {
    use alloc::vec::Vec;
    use zerocopy::IntoBytes;
    use zerocopy::little_endian::U64;

    use super::*;

    fn reply_body(data: &[u8]) -> Vec<u8> {
        let head = FrameReply {
            status: 3,
            flags: Flags::ASSIGNED,
            unit_id: 2,
            sys_time: U64::new(1_000),
            rx_sys_time: U64::new(900),
            telemetry: autd3_cpu_wire::payload::Telemetry {
                fifo_drop: 5.into(),
                ..Default::default()
            },
            fpga_state: 0x0C,
        };
        [head.as_bytes(), data].concat()
    }

    #[test]
    fn a_frame_reply_is_read_with_its_device_and_flags() {
        let parsed =
            DeviceReply::parse(2, Header::new(Kind::Frame, 9), &reply_body(&[7, 8])).unwrap();
        assert_eq!(
            parsed,
            DeviceReply {
                device: 2,
                msg_id: 9,
                status: 3,
                flags: Flags::ASSIGNED,
                unit_id: 2,
                sys_time: 1_000,
                rx_sys_time: 900,
                telemetry: Telemetry {
                    fifo_drop: 5,
                    ..Telemetry::default()
                },
                fpga_state: FpgaState(0x0C),
                data: ReplyData::from_slice(&[7, 8]),
            }
        );
    }

    #[test]
    fn a_reply_of_another_kind_version_or_length_is_not_read() {
        let body = reply_body(&[]);
        assert!(DeviceReply::parse(0, Header::new(Kind::Heartbeat, 1), &body).is_some());
        assert!(DeviceReply::parse(0, Header::new(Kind::Discover, 1), &body).is_none());
        let mut other_version = Header::new(Kind::Frame, 1);
        other_version.version = PROTOCOL_VERSION.wrapping_add(1);
        assert!(DeviceReply::parse(0, other_version, &body).is_none());
        assert!(
            DeviceReply::parse(0, Header::new(Kind::Frame, 1), &body[..body.len() - 1]).is_none()
        );
    }

    #[test]
    fn a_reply_whose_data_exceeds_the_reply_limit_is_not_read() {
        let header = Header::new(Kind::Frame, 1);
        let at_limit = reply_body(&[1; REPLY_DATA_BYTES_MAX]);
        assert_eq!(
            DeviceReply::parse(0, header, &at_limit).unwrap().data(),
            [1; REPLY_DATA_BYTES_MAX]
        );
        let over_limit = reply_body(&[1; REPLY_DATA_BYTES_MAX + 1]);
        assert!(DeviceReply::parse(0, header, &over_limit).is_none());
    }
}
