#![allow(
    clippy::cast_possible_truncation,
    clippy::cast_sign_loss,
    clippy::cast_lossless
)]

use core::f32::consts::PI;

use autd3_rs_core::common::{Angle, Freq};
use autd3_rs_core::value::{SamplingConfig, UltrasoundFreq};

use crate::error::ModulationError;
use crate::quantize::quantize;
use crate::sampling::samples_and_cycles;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SineOption {
    pub amplitude: u8,
    pub offset: u8,
    pub phase: Angle,
    pub clamp: bool,
}

impl Default for SineOption {
    fn default() -> Self {
        Self {
            amplitude: 0xFF,
            offset: 0x80,
            phase: Angle::ZERO,
            clamp: false,
        }
    }
}

pub(crate) fn sine_samples(
    freq: Freq,
    option: SineOption,
    config: SamplingConfig,
    ultrasound_freq: UltrasoundFreq,
) -> Result<impl ExactSizeIterator<Item = f32>, ModulationError> {
    let (n, rep) = samples_and_cycles(freq, config, ultrasound_freq)?;

    let amplitude = f32::from(option.amplitude);
    let offset = f32::from(option.offset);
    let phase = option.phase.rad();

    Ok((0..n).map(move |i| {
        let t = ((rep * i as u64) % n as u64) as f32 / n as f32;
        (amplitude / 2.0 * (2.0 * PI * t + phase).sin()) + offset
    }))
}

pub fn sine(
    freq: Freq,
    option: &SineOption,
    config: SamplingConfig,
    #[cfg(feature = "dynamic-freq")] ultrasound_freq: UltrasoundFreq,
    dst: &mut Vec<u8>,
) -> Result<(), ModulationError> {
    #[cfg(not(feature = "dynamic-freq"))]
    let ultrasound_freq = UltrasoundFreq::DEFAULT;
    sine_at(freq, *option, config, ultrasound_freq, dst)
}

fn sine_at(
    freq: Freq,
    option: SineOption,
    config: SamplingConfig,
    ultrasound_freq: UltrasoundFreq,
    dst: &mut Vec<u8>,
) -> Result<(), ModulationError> {
    quantize(
        sine_samples(freq, option, config, ultrasound_freq)?,
        option.clamp,
        dst,
    )
}

#[cfg(test)]
mod tests {
    use autd3_rs_core::units::Hz;
    use rstest::rstest;

    use super::*;
    use core::num::NonZeroU16;

    const F40K: UltrasoundFreq = UltrasoundFreq::DEFAULT;
    const DIV1: SamplingConfig = SamplingConfig::new(NonZeroU16::MIN);
    const DIV10: SamplingConfig = SamplingConfig::new(NonZeroU16::new(10).unwrap());

    const SINE_200HZ_DEFAULT: &[u8] = &[
        128, 167, 202, 231, 249, 255, 249, 231, 202, 167, 127, 88, 53, 24, 6, 0, 6, 24, 53, 88,
    ];

    #[rstest]
    #[case::integer_frequency(200 * Hz)]
    #[case::float_frequency(200.0 * Hz)]
    fn sine_200hz_default_matches_reference(#[case] freq: Freq) {
        let mut buf = Vec::new();
        sine_at(freq, SineOption::default(), DIV10, F40K, &mut buf).unwrap();
        assert_eq!(buf.as_slice(), SINE_200HZ_DEFAULT);
    }

    #[rstest]
    #[case(20, DIV10)]
    #[case(200, DIV1)]
    fn sine_sample_count_follows_the_sampling_config(
        #[case] expected: usize,
        #[case] config: SamplingConfig,
    ) {
        let mut buf = Vec::new();
        sine_at(200 * Hz, SineOption::default(), config, F40K, &mut buf).unwrap();
        assert_eq!(expected, buf.len());
    }

    #[test]
    fn sine_samples_stay_accurate_with_many_samples_and_cycles() {
        let (n, rep) = samples_and_cycles(1999.75 * Hz, DIV10, F40K).unwrap();
        assert_eq!((16000, 7999), (n, rep));
        sine_samples(1999.75 * Hz, SineOption::default(), DIV10, F40K)
            .unwrap()
            .enumerate()
            .for_each(|(i, v)| {
                let t = (rep * i as u64) as f64 / n as f64;
                let expected = 127.5 * (2.0 * core::f64::consts::PI * t).sin() + 128.0;
                assert!(
                    (f64::from(v) - expected).abs() < 1e-2,
                    "i={i}: {v} vs {expected}"
                );
            });
    }

    #[test]
    fn sine_zero_frequency_errors() {
        let mut buf = Vec::new();
        assert!(sine_at(0 * Hz, SineOption::default(), DIV10, F40K, &mut buf).is_err());
    }

    #[test]
    fn sine_out_of_range_errors_unless_clamped() {
        let mut buf = Vec::new();
        let opt = SineOption {
            offset: 0x00,
            ..Default::default()
        };
        assert!(sine_at(200 * Hz, opt, DIV10, F40K, &mut buf).is_err());

        let opt = SineOption {
            offset: 0x00,
            clamp: true,
            ..Default::default()
        };
        sine_at(200 * Hz, opt, DIV10, F40K, &mut buf).unwrap();
        assert_eq!(
            buf.as_slice(),
            &[
                0, 39, 74, 103, 121, 127, 121, 103, 74, 39, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            ]
        );
    }

    #[test]
    fn sine_out_of_range_error_leaves_zero_at_the_offending_samples() {
        let mut buf = vec![1, 2, 3];
        let opt = SineOption {
            offset: 0xFF,
            ..Default::default()
        };
        assert_eq!(
            sine_at(200 * Hz, opt, DIV10, F40K, &mut buf),
            Err(ModulationError::ValueOutOfRange)
        );
        assert_eq!(
            buf.as_slice(),
            &[
                255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 254, 215, 180, 151, 133, 127, 133, 151, 180, 215
            ]
        );
    }

    #[test]
    fn sine_nan_phase_is_reported() {
        let mut buf = Vec::new();
        let opt = SineOption {
            phase: Angle::from_rad(f32::NAN),
            clamp: true,
            ..Default::default()
        };
        assert_eq!(
            sine_at(200 * Hz, opt, DIV10, F40K, &mut buf),
            Err(ModulationError::ValueNaN)
        );
    }
}
