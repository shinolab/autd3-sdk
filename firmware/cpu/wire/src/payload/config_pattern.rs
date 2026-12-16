use core::num::{NonZeroU8, NonZeroU16};

use zerocopy::little_endian::{U16, U32};
use zerocopy::{Immutable, IntoBytes, KnownLayout, TryFromBytes, Unaligned};

use super::{PayloadBuildError, try_read_exact};
use crate::fpga_params::{EMISSION_MAX_INDICES, EmissionType, NUM_FOCI_MAX, REP_INFINITE};
use crate::layout::{BUFFER_SIZE_MIN, MAX_FOCI_TOTAL};
use crate::value::{LoopBehavior, SamplingConfig};
use crate::{Error, PatternBank};

#[derive(TryFromBytes, IntoBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
pub struct ConfigPatternPayload {
    bank: PatternBank,
    emission_type: EmissionType,
    divider: U16,
    size: U32,
    num_foci: Option<NonZeroU8>,
    wavelength: U16,
    rep: U16,
}

impl ConfigPatternPayload {
    pub fn raw(
        bank: PatternBank,
        config: SamplingConfig,
        size: usize,
        loop_behavior: LoopBehavior,
    ) -> Result<Self, PayloadBuildError> {
        if !(1..=EMISSION_MAX_INDICES as usize).contains(&size) {
            return Err(PayloadBuildError::StmSizeOutOfRange {
                size,
                min: 1,
                max: EMISSION_MAX_INDICES as usize,
            });
        }
        if size < BUFFER_SIZE_MIN && loop_behavior != LoopBehavior::Infinite {
            return Err(PayloadBuildError::FiniteLoopNeedsMultipleSamples { size });
        }
        Ok(Self {
            bank,
            emission_type: EmissionType::Raw,
            divider: U16::new(config.divide().get()),
            size: U32::new(size as u32),
            num_foci: None,
            wavelength: U16::new(0),
            rep: U16::new(loop_behavior.rep()),
        })
    }

    #[allow(clippy::cast_sign_loss, clippy::cast_possible_truncation)]
    pub fn wavelength_from_mm(wavelength_mm: f32) -> Result<NonZeroU16, PayloadBuildError> {
        let wavelength = wavelength_mm * 2560.0 + 0.5;
        if wavelength >= f32::from(u16::MAX) + 1.0 {
            return Err(PayloadBuildError::WavelengthTooLarge {
                mm: wavelength_mm,
                max: f32::from(u16::MAX) / 2560.0,
            });
        }
        NonZeroU16::new(wavelength as u16).ok_or(PayloadBuildError::WavelengthZero)
    }

    #[allow(clippy::cast_sign_loss, clippy::cast_possible_truncation)]
    pub fn wavelength_from_sound_speed_at_40khz(
        sound_speed_m_s: f32,
    ) -> Result<NonZeroU16, PayloadBuildError> {
        let sound_speed = sound_speed_m_s * 64.0 + 0.5;
        if sound_speed >= f32::from(u16::MAX) + 1.0 {
            return Err(PayloadBuildError::SoundSpeedTooLarge {
                m_s: sound_speed_m_s,
                max: f32::from(u16::MAX) / 64.0,
            });
        }
        NonZeroU16::new(sound_speed as u16).ok_or(PayloadBuildError::SoundSpeedZero)
    }

    pub fn foci(
        bank: PatternBank,
        config: SamplingConfig,
        size: usize,
        num_foci: u8,
        wavelength: NonZeroU16,
        loop_behavior: LoopBehavior,
    ) -> Result<Self, PayloadBuildError> {
        if size < BUFFER_SIZE_MIN {
            return Err(PayloadBuildError::PatternSizeTooSmall {
                size,
                min: BUFFER_SIZE_MIN,
            });
        }
        let Some(foci_per_index) = NonZeroU8::new(num_foci).filter(|n| n.get() <= NUM_FOCI_MAX)
        else {
            return Err(PayloadBuildError::NumFociOutOfRange {
                num_foci,
                max: NUM_FOCI_MAX,
            });
        };
        if size > MAX_FOCI_TOTAL / usize::from(num_foci) {
            return Err(PayloadBuildError::StmFociExceedCapacity {
                size,
                num_foci,
                capacity: MAX_FOCI_TOTAL,
            });
        }
        Ok(Self {
            bank,
            emission_type: EmissionType::Foci,
            divider: U16::new(config.divide().get()),
            size: U32::new(size as u32),
            num_foci: Some(foci_per_index),
            wavelength: U16::new(wavelength.get()),
            rep: U16::new(loop_behavior.rep()),
        })
    }

    #[must_use]
    pub const fn bank(&self) -> PatternBank {
        self.bank
    }

    #[must_use]
    pub const fn emission_type(&self) -> EmissionType {
        self.emission_type
    }

    #[must_use]
    pub const fn divider(&self) -> u16 {
        self.divider.get()
    }

    #[must_use]
    pub const fn size(&self) -> u32 {
        self.size.get()
    }

    #[must_use]
    pub const fn num_foci(&self) -> Option<NonZeroU8> {
        self.num_foci
    }

    #[must_use]
    pub const fn wavelength(&self) -> u16 {
        self.wavelength.get()
    }

    #[must_use]
    pub const fn rep(&self) -> u16 {
        self.rep.get()
    }

    pub fn parse(payload: &[u8]) -> Result<Self, Error> {
        let p = try_read_exact::<Self>(payload)?;
        if p.divider() == 0 {
            return Err(Error::InvalidPayload);
        }
        let size = p.size();
        match p.emission_type {
            EmissionType::Raw => {
                if !(1..=EMISSION_MAX_INDICES).contains(&size)
                    || (size < BUFFER_SIZE_MIN as u32 && p.rep.get() != REP_INFINITE)
                {
                    return Err(Error::InvalidPayload);
                }
            }
            EmissionType::Foci => {
                if p.wavelength() == 0
                    || p.num_foci.is_none_or(|num_foci| {
                        num_foci.get() > NUM_FOCI_MAX
                            || !(BUFFER_SIZE_MIN as u32
                                ..=MAX_FOCI_TOTAL as u32 / u32::from(num_foci.get()))
                                .contains(&size)
                    })
                {
                    return Err(Error::InvalidPayload);
                }
            }
        }
        Ok(p)
    }
}

assert_layout!(ConfigPatternPayload {
    bank: 0,
    emission_type: 1,
    divider: 2,
    size: 4,
    num_foci: 8,
    wavelength: 9,
    rep: 11,
} size 13);

#[cfg(test)]
mod tests {
    use rstest::rstest;
    use zerocopy::IntoBytes;

    use super::*;

    const WAVELENGTH: NonZeroU16 = NonZeroU16::new(21760).unwrap();
    const MAX_INDICES: usize = EMISSION_MAX_INDICES as usize;

    #[rstest]
    #[case(1, LoopBehavior::Infinite)]
    #[case(BUFFER_SIZE_MIN, LoopBehavior::ONCE)]
    #[case(MAX_INDICES, LoopBehavior::Finite(NonZeroU16::new(4).unwrap()))]
    fn a_built_raw_payload_passes_parse(#[case] size: usize, #[case] loop_behavior: LoopBehavior) {
        let built = ConfigPatternPayload::raw(
            PatternBank::B1,
            SamplingConfig::new(NonZeroU16::new(10).unwrap()),
            size,
            loop_behavior,
        )
        .unwrap();
        let parsed = ConfigPatternPayload::parse(built.as_bytes()).unwrap();
        assert_eq!(parsed.bank, PatternBank::B1);
        assert_eq!(parsed.emission_type, EmissionType::Raw);
        assert_eq!(parsed.divider.get(), 10);
        assert_eq!(parsed.size.get() as usize, size);
        assert_eq!(parsed.num_foci, None);
        assert_eq!(parsed.wavelength.get(), 0);
        assert_eq!(parsed.rep.get(), loop_behavior.rep());
    }

    #[rstest]
    #[case(0)]
    #[case(MAX_INDICES + 1)]
    #[case(usize::MAX)]
    fn a_raw_size_outside_the_bank_is_rejected(#[case] size: usize) {
        assert_eq!(
            ConfigPatternPayload::raw(
                PatternBank::B0,
                SamplingConfig::new(NonZeroU16::new(10).unwrap()),
                size,
                LoopBehavior::Infinite
            )
            .err(),
            Some(PayloadBuildError::StmSizeOutOfRange {
                size,
                min: 1,
                max: MAX_INDICES,
            })
        );
    }

    #[test]
    fn a_single_raw_index_needs_an_infinite_loop() {
        assert_eq!(
            ConfigPatternPayload::raw(
                PatternBank::B0,
                SamplingConfig::new(NonZeroU16::new(10).unwrap()),
                1,
                LoopBehavior::ONCE
            )
            .err(),
            Some(PayloadBuildError::FiniteLoopNeedsMultipleSamples { size: 1 })
        );
    }

    #[rstest]
    #[case(BUFFER_SIZE_MIN, 1)]
    #[case(MAX_FOCI_TOTAL, 1)]
    #[case(MAX_FOCI_TOTAL / usize::from(NUM_FOCI_MAX), NUM_FOCI_MAX)]
    fn a_built_foci_payload_passes_parse(#[case] size: usize, #[case] num_foci: u8) {
        let built = ConfigPatternPayload::foci(
            PatternBank::B1,
            SamplingConfig::new(NonZeroU16::new(10).unwrap()),
            size,
            num_foci,
            WAVELENGTH,
            LoopBehavior::Finite(NonZeroU16::new(8).unwrap()),
        )
        .unwrap();
        let parsed = ConfigPatternPayload::parse(built.as_bytes()).unwrap();
        assert_eq!(parsed.emission_type, EmissionType::Foci);
        assert_eq!(parsed.size.get() as usize, size);
        assert_eq!(parsed.num_foci.map(NonZeroU8::get), Some(num_foci));
        assert_eq!(parsed.wavelength.get(), 21760);
        assert_eq!(parsed.rep.get(), 7);
    }

    #[rstest]
    #[case(
        BUFFER_SIZE_MIN - 1,
        1,
        PayloadBuildError::PatternSizeTooSmall { size: BUFFER_SIZE_MIN - 1, min: BUFFER_SIZE_MIN }
    )]
    #[case(
        BUFFER_SIZE_MIN,
        0,
        PayloadBuildError::NumFociOutOfRange { num_foci: 0, max: NUM_FOCI_MAX }
    )]
    #[case(
        BUFFER_SIZE_MIN,
        NUM_FOCI_MAX + 1,
        PayloadBuildError::NumFociOutOfRange { num_foci: NUM_FOCI_MAX + 1, max: NUM_FOCI_MAX }
    )]
    #[case(
        MAX_FOCI_TOTAL + 1,
        1,
        PayloadBuildError::StmFociExceedCapacity {
            size: MAX_FOCI_TOTAL + 1,
            num_foci: 1,
            capacity: MAX_FOCI_TOTAL,
        }
    )]
    #[case(
        MAX_FOCI_TOTAL / usize::from(NUM_FOCI_MAX) + 1,
        NUM_FOCI_MAX,
        PayloadBuildError::StmFociExceedCapacity {
            size: MAX_FOCI_TOTAL / usize::from(NUM_FOCI_MAX) + 1,
            num_foci: NUM_FOCI_MAX,
            capacity: MAX_FOCI_TOTAL,
        }
    )]
    fn an_invalid_foci_config_is_rejected(
        #[case] size: usize,
        #[case] num_foci: u8,
        #[case] expected: PayloadBuildError,
    ) {
        assert_eq!(
            ConfigPatternPayload::foci(
                PatternBank::B0,
                SamplingConfig::new(NonZeroU16::new(10).unwrap()),
                size,
                num_foci,
                WAVELENGTH,
                LoopBehavior::ONCE
            )
            .err(),
            Some(expected)
        );
    }

    #[rstest]
    #[case(1.0 / 2560.0, 1)]
    #[case(0.5 / 2560.0, 1)]
    #[case(8.5, 21760)]
    #[case(65535.0 / 2560.0, u16::MAX)]
    #[case(65535.4 / 2560.0, u16::MAX)]
    fn a_wavelength_is_carried_in_units_of_one_2560th_mm(#[case] mm: f32, #[case] units: u16) {
        assert_eq!(
            ConfigPatternPayload::wavelength_from_mm(mm).map(NonZeroU16::get),
            Ok(units)
        );
    }

    #[rstest]
    #[case(0.0)]
    #[case(0.4 / 2560.0)]
    #[case(-8.5)]
    #[case(f32::NAN)]
    fn a_wavelength_that_rounds_to_zero_is_rejected(#[case] mm: f32) {
        assert_eq!(
            ConfigPatternPayload::wavelength_from_mm(mm),
            Err(PayloadBuildError::WavelengthZero)
        );
    }

    #[rstest]
    #[case(65536.0 / 2560.0)]
    #[case(f32::INFINITY)]
    fn a_wavelength_above_the_field_is_rejected(#[case] mm: f32) {
        assert_eq!(
            ConfigPatternPayload::wavelength_from_mm(mm),
            Err(PayloadBuildError::WavelengthTooLarge {
                mm,
                max: 65535.0 / 2560.0,
            })
        );
    }

    #[rstest]
    #[case(1.0 / 64.0, 1)]
    #[case(0.5 / 64.0, 1)]
    #[case(340.0, 21760)]
    #[case(65535.0 / 64.0, u16::MAX)]
    #[case(65535.4 / 64.0, u16::MAX)]
    fn a_sound_speed_is_carried_as_the_40_khz_wavelength(#[case] m_s: f32, #[case] units: u16) {
        assert_eq!(
            ConfigPatternPayload::wavelength_from_sound_speed_at_40khz(m_s).map(NonZeroU16::get),
            Ok(units)
        );
    }

    #[rstest]
    #[case(0.0)]
    #[case(0.4 / 64.0)]
    #[case(-340.0)]
    #[case(f32::NAN)]
    fn a_sound_speed_that_rounds_to_zero_is_rejected(#[case] m_s: f32) {
        assert_eq!(
            ConfigPatternPayload::wavelength_from_sound_speed_at_40khz(m_s),
            Err(PayloadBuildError::SoundSpeedZero)
        );
    }

    #[rstest]
    #[case(65536.0 / 64.0)]
    #[case(f32::INFINITY)]
    fn a_sound_speed_above_the_field_is_rejected(#[case] m_s: f32) {
        assert_eq!(
            ConfigPatternPayload::wavelength_from_sound_speed_at_40khz(m_s),
            Err(PayloadBuildError::SoundSpeedTooLarge {
                m_s,
                max: 65535.0 / 64.0,
            })
        );
    }
}
