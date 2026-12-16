use zerocopy::little_endian::U16;
use zerocopy::{FromBytes, Immutable, IntoBytes, KnownLayout, Unaligned};

use super::try_read_exact;
use crate::Error;
use crate::value::UltrasoundFreq;

#[derive(FromBytes, IntoBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
pub struct SetUltrasoundFreqPayload {
    pub ticks_per_ms: U16,
}

impl SetUltrasoundFreqPayload {
    #[must_use]
    pub const fn encode(freq: UltrasoundFreq) -> Self {
        Self {
            ticks_per_ms: U16::new(freq.ticks_per_ms()),
        }
    }

    pub fn parse(payload: &[u8]) -> Result<UltrasoundFreq, Error> {
        let p = try_read_exact::<Self>(payload)?;
        UltrasoundFreq::from_ticks_per_ms(p.ticks_per_ms.get()).ok_or(Error::InvalidPayload)
    }
}

assert_layout!(SetUltrasoundFreqPayload { ticks_per_ms: 0 } size 2);

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_achievable_frequency_round_trips_through_the_payload() {
        for k in [19968, 20278, 20480, 20992] {
            let freq = UltrasoundFreq::from_ticks_per_ms(k).unwrap();
            let payload = SetUltrasoundFreqPayload::encode(freq);
            assert_eq!(payload.as_bytes(), k.to_le_bytes());
            assert_eq!(
                SetUltrasoundFreqPayload::parse(payload.as_bytes()),
                Ok(freq)
            );
        }
    }

    #[test]
    fn an_unachievable_rate_or_wrong_length_is_rejected() {
        for k in [0u16, 19967, 20275, 20993, u16::MAX] {
            assert_eq!(
                SetUltrasoundFreqPayload::parse(&k.to_le_bytes()),
                Err(Error::InvalidPayload)
            );
        }
        assert_eq!(
            SetUltrasoundFreqPayload::parse(&[0]),
            Err(Error::InvalidPayload)
        );
        assert_eq!(
            SetUltrasoundFreqPayload::parse(&[0, 0x50, 0]),
            Err(Error::InvalidPayload)
        );
    }
}
