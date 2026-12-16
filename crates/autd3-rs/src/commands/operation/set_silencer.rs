use core::num::NonZeroU16;
use core::time::Duration;

use autd3_cpu_wire::payload::SilencerPayload;

use crate::datagram::Datagram;
use crate::error::Error;
use crate::geometry::Device;
use crate::params::{
    SILENCER_DEFAULT_COMPLETION_STEPS_INTENSITY, SILENCER_DEFAULT_COMPLETION_STEPS_PHASE,
};
use crate::protocol::Cmd;
use crate::value::UltrasoundFreq;

use super::{Operation, encode_header_only};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct FixedCompletionTime {
    pub intensity: Duration,
    pub phase: Duration,
    pub strict_mode: bool,
    #[cfg(feature = "dynamic-freq")]
    pub ultrasound_freq: UltrasoundFreq,
}

impl Default for FixedCompletionTime {
    fn default() -> Self {
        let ultrasound_freq = UltrasoundFreq::DEFAULT;
        Self {
            intensity: ultrasound_freq
                .periods(u32::from(SILENCER_DEFAULT_COMPLETION_STEPS_INTENSITY)),
            phase: ultrasound_freq.periods(u32::from(SILENCER_DEFAULT_COMPLETION_STEPS_PHASE)),
            strict_mode: true,
            #[cfg(feature = "dynamic-freq")]
            ultrasound_freq,
        }
    }
}

impl FixedCompletionTime {
    fn payload(&self) -> Result<SilencerPayload, Error> {
        #[cfg(feature = "dynamic-freq")]
        let ultrasound_freq = self.ultrasound_freq;
        #[cfg(not(feature = "dynamic-freq"))]
        let ultrasound_freq = UltrasoundFreq::DEFAULT;
        Ok(SilencerPayload::fixed_completion_time(
            self.intensity,
            self.phase,
            self.strict_mode,
            ultrasound_freq,
        )?)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct FixedUpdateRate {
    pub intensity: NonZeroU16,
    pub phase: NonZeroU16,
}

impl FixedUpdateRate {
    fn payload(self) -> SilencerPayload {
        SilencerPayload::fixed_update_rate(self.intensity, self.phase)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SilencerConfig {
    FixedCompletionTime(FixedCompletionTime),
    FixedUpdateRate(FixedUpdateRate),
}

impl Default for SilencerConfig {
    fn default() -> Self {
        Self::FixedCompletionTime(FixedCompletionTime::default())
    }
}

impl From<FixedCompletionTime> for SilencerConfig {
    fn from(config: FixedCompletionTime) -> Self {
        Self::FixedCompletionTime(config)
    }
}

impl From<FixedUpdateRate> for SilencerConfig {
    fn from(config: FixedUpdateRate) -> Self {
        Self::FixedUpdateRate(config)
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SetSilencer {
    pub config: SilencerConfig,
}

impl SetSilencer {
    #[must_use]
    pub fn new(config: impl Into<SilencerConfig>) -> Self {
        Self {
            config: config.into(),
        }
    }

    #[must_use]
    pub const fn disable() -> Self {
        Self {
            config: SilencerConfig::FixedCompletionTime(FixedCompletionTime {
                intensity: UltrasoundFreq::DEFAULT.period(),
                phase: UltrasoundFreq::DEFAULT.period(),
                strict_mode: false,
                #[cfg(feature = "dynamic-freq")]
                ultrasound_freq: UltrasoundFreq::DEFAULT,
            }),
        }
    }
}

impl crate::sealed::Sealed for SetSilencer {}

impl Operation for SetSilencer {
    fn encode(&self, _device: &Device, out: &mut Datagram) -> Result<(), Error> {
        let payload = match self.config {
            SilencerConfig::FixedCompletionTime(config) => config.payload()?,
            SilencerConfig::FixedUpdateRate(config) => config.payload(),
        };
        encode_header_only(out, Cmd::SetSilencer, &payload);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::error::PayloadError;
    use crate::test_utils::encode;
    use autd3_cpu_wire::payload::PayloadBuildError;
    use autd3_cpu_wire::payload::{SILENCER_DEFAULT_UPDATE_RATE, SilencerFlags};
    use rstest::rstest;

    const ENCODED: (Cmd, usize) = (Cmd::SetSilencer, size_of::<SilencerPayload>());

    const PERIOD: Duration = UltrasoundFreq::DEFAULT.period();

    fn nz(v: u16) -> NonZeroU16 {
        NonZeroU16::new(v).unwrap()
    }

    #[test]
    fn fixed_completion_time_lays_out_fields() {
        let (encoded, payload) = encode(&SetSilencer::new(FixedCompletionTime {
            intensity: PERIOD * 5,
            phase: PERIOD * 7,
            strict_mode: true,
            #[cfg(feature = "dynamic-freq")]
            ultrasound_freq: UltrasoundFreq::DEFAULT,
        }))
        .unwrap();

        assert_eq!(encoded, ENCODED);
        assert_eq!(payload[0], SilencerFlags::STRICT_MODE.bits());
        assert_eq!(&payload[1..3], &SILENCER_DEFAULT_UPDATE_RATE.to_le_bytes());
        assert_eq!(&payload[3..5], &SILENCER_DEFAULT_UPDATE_RATE.to_le_bytes());
        assert_eq!(&payload[5..7], &5u16.to_le_bytes());
        assert_eq!(&payload[7..9], &7u16.to_le_bytes());
        assert!(payload[9..].iter().all(|&b| b == 0));
    }

    #[test]
    fn default_is_fixed_completion_time_10_40_strict() {
        assert_eq!(
            SetSilencer::default(),
            SetSilencer::new(FixedCompletionTime::default())
        );
        let (encoded, payload) = encode(&SetSilencer::default()).unwrap();
        assert_eq!(encoded, ENCODED);
        assert_eq!(payload[0], SilencerFlags::STRICT_MODE.bits());
        assert_eq!(&payload[5..7], &10u16.to_le_bytes());
        assert_eq!(&payload[7..9], &40u16.to_le_bytes());
    }

    #[test]
    fn disable_is_one_step_non_strict() {
        let (encoded, payload) = encode(&SetSilencer::disable()).unwrap();
        assert_eq!(encoded, ENCODED);
        assert_eq!(payload[0], 0);
        assert_eq!(&payload[5..7], &1u16.to_le_bytes());
        assert_eq!(&payload[7..9], &1u16.to_le_bytes());
    }

    #[test]
    fn fixed_completion_time_non_strict_clears_flag() {
        let (encoded, payload) = encode(&SetSilencer::new(FixedCompletionTime {
            strict_mode: false,
            ..Default::default()
        }))
        .unwrap();
        assert_eq!(encoded, ENCODED);
        assert_eq!(payload[0], 0);
    }

    #[test]
    fn fixed_update_rate_sets_mode_flag() {
        let (encoded, payload) = encode(&SetSilencer::new(FixedUpdateRate {
            intensity: nz(8),
            phase: nz(16),
        }))
        .unwrap();

        assert_eq!(encoded, ENCODED);
        assert_eq!(payload[0], SilencerFlags::FIXED_UPDATE_RATE_MODE.bits());
        assert_eq!(&payload[1..3], &8u16.to_le_bytes());
        assert_eq!(&payload[3..5], &16u16.to_le_bytes());
        assert_eq!(&payload[5..7], &10u16.to_le_bytes());
        assert_eq!(&payload[7..9], &40u16.to_le_bytes());
        assert!(payload[9..].iter().all(|&b| b == 0));
    }

    #[test]
    fn rejects_non_multiple_completion_time() {
        assert!(matches!(
            encode(&SetSilencer::new(FixedCompletionTime {
                intensity: PERIOD + Duration::from_nanos(1),
                phase: PERIOD,
                strict_mode: true,
                #[cfg(feature = "dynamic-freq")]
                ultrasound_freq: UltrasoundFreq::DEFAULT,
            })),
            Err(Error::InvalidPayload(PayloadError::Build(
                PayloadBuildError::SilencerCompletionTimeNotMultiple(_)
            )))
        ));
    }

    #[rstest]
    #[case::zero(Duration::ZERO)]
    #[case::beyond_the_wire_range(PERIOD * 65536)]
    fn rejects_out_of_range_completion_time(#[case] intensity: Duration) {
        assert!(matches!(
            encode(&SetSilencer::new(FixedCompletionTime {
                intensity,
                phase: PERIOD,
                strict_mode: true,
                #[cfg(feature = "dynamic-freq")]
                ultrasound_freq: UltrasoundFreq::DEFAULT,
            })),
            Err(Error::InvalidPayload(PayloadError::Build(
                PayloadBuildError::SilencerCompletionTimeOutOfRange(_)
            )))
        ));
    }

    #[cfg(feature = "dynamic-freq")]
    #[test]
    fn a_completion_time_is_converted_at_the_given_frequency() {
        let ultrasound_freq = UltrasoundFreq::from_ticks_per_ms(20278).unwrap();
        let (_, payload) = encode(&SetSilencer::new(FixedCompletionTime {
            intensity: ultrasound_freq.periods(10),
            phase: ultrasound_freq.periods(40),
            strict_mode: true,
            ultrasound_freq,
        }))
        .unwrap();
        assert_eq!(&payload[5..7], &10u16.to_le_bytes());
        assert_eq!(&payload[7..9], &40u16.to_le_bytes());
        assert!(matches!(
            encode(&SetSilencer::new(FixedCompletionTime {
                ultrasound_freq,
                ..Default::default()
            })),
            Err(Error::InvalidPayload(PayloadError::Build(
                PayloadBuildError::SilencerCompletionTimeNotMultiple(_)
            )))
        ));
    }
}
