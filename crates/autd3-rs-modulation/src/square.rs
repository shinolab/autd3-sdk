#![allow(clippy::cast_possible_truncation, clippy::cast_sign_loss)]

use autd3_rs_core::common::Freq;
use autd3_rs_core::value::{SamplingConfig, UltrasoundFreq};

use crate::error::ModulationError;
use crate::sampling::samples_and_cycles;

#[derive(Clone, Debug, PartialEq)]
pub struct SquareOption {
    pub low: u8,
    pub high: u8,
    pub duty: f32,
}

impl Default for SquareOption {
    fn default() -> Self {
        Self {
            low: u8::MIN,
            high: u8::MAX,
            duty: 0.5,
        }
    }
}

pub fn square(
    freq: Freq,
    option: &SquareOption,
    config: SamplingConfig,
    #[cfg(feature = "dynamic-freq")] ultrasound_freq: UltrasoundFreq,
    dst: &mut Vec<u8>,
) -> Result<(), ModulationError> {
    #[cfg(not(feature = "dynamic-freq"))]
    let ultrasound_freq = UltrasoundFreq::DEFAULT;
    square_at(freq, option, config, ultrasound_freq, dst)
}

fn square_at(
    freq: Freq,
    option: &SquareOption,
    config: SamplingConfig,
    ultrasound_freq: UltrasoundFreq,
    dst: &mut Vec<u8>,
) -> Result<(), ModulationError> {
    if !(0.0..=1.0).contains(&option.duty) {
        return Err(ModulationError::DutyOutOfRange { duty: option.duty });
    }

    let (n, rep) = samples_and_cycles(freq, config, ultrasound_freq)?;

    dst.clear();
    dst.reserve(n);
    dst.extend((0..rep).flat_map(|i| {
        let size = ((n as u64 + i) / rep) as usize;
        let n_high = (size as f32 * option.duty) as usize;
        core::iter::repeat_n(option.high, n_high)
            .chain(core::iter::repeat_n(option.low, size - n_high))
    }));
    Ok(())
}

#[cfg(test)]
mod tests {
    use autd3_rs_core::units::Hz;
    use rstest::rstest;

    use super::*;
    use core::num::NonZeroU16;

    const F40K: UltrasoundFreq = UltrasoundFreq::DEFAULT;
    const DIV10: SamplingConfig = SamplingConfig::new(NonZeroU16::new(10).unwrap());

    #[test]
    fn square_matches_legacy_vectors() {
        let mut buf = Vec::new();
        square_at(200 * Hz, &SquareOption::default(), DIV10, F40K, &mut buf).unwrap();
        assert_eq!(
            buf.as_slice(),
            &[
                255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            ]
        );
    }

    #[test]
    fn square_uneven_segments_match_legacy() {
        let mut buf = Vec::new();
        square_at(781.25 * Hz, &SquareOption::default(), DIV10, F40K, &mut buf).unwrap();
        assert_eq!(
            buf.as_slice(),
            &[
                255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255,
                255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0,
                0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0,
                255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255,
                255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 0,
                0, 0, 255, 255, 255, 0, 0, 0, 255, 255, 255, 0, 0, 0, 255, 255, 255, 0, 0, 0
            ]
        );
    }

    #[rstest]
    #[case::duty_zero(u8::MIN, 200 * Hz, SquareOption { duty: 0.0, ..Default::default() })]
    #[case::duty_one(u8::MAX, 200 * Hz, SquareOption { duty: 1.0, ..Default::default() })]
    #[case::low_high_swap(u8::MAX, 150.0 * Hz, SquareOption { low: u8::MAX, ..Default::default() })]
    fn square_flat_output(#[case] expected: u8, #[case] freq: Freq, #[case] option: SquareOption) {
        let mut buf = Vec::new();
        square_at(freq, &option, DIV10, F40K, &mut buf).unwrap();
        assert!(buf.iter().all(|&x| x == expected));
    }

    #[rstest]
    #[case(-0.1)]
    #[case(1.1)]
    fn square_duty_out_of_range_errors(#[case] duty: f32) {
        let mut buf = Vec::new();
        assert!(
            square_at(
                150.0 * Hz,
                &SquareOption {
                    duty,
                    ..Default::default()
                },
                DIV10,
                F40K,
                &mut buf,
            )
            .is_err()
        );
    }

    #[test]
    fn square_zero_frequency_errors() {
        let mut buf = Vec::new();
        assert!(square_at(0 * Hz, &SquareOption::default(), DIV10, F40K, &mut buf).is_err());
    }
}
