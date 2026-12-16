#![allow(clippy::cast_possible_truncation, clippy::cast_sign_loss)]

use core::num::NonZeroU16;

use autd3_rs_core::Freq;
use autd3_rs_core::params::MOD_BUFFER_SAMPLES;
use autd3_rs_core::value::{SamplingConfig, UltrasoundFreq};

use crate::error::ModulationError;

#[must_use]
const fn is_integer(a: f64) -> bool {
    let dist = 0.5 - (a.fract() - 0.5).abs();
    dist < 1e-6 + a.abs() * (f64::EPSILON * 16.0)
}

fn ultrasound_hz_times_64(ultrasound_freq: UltrasoundFreq) -> u64 {
    125 * u64::from(ultrasound_freq.ticks_per_ms())
}

#[must_use]
pub fn samples_per_period(
    divider: NonZeroU16,
    freq: Freq,
    #[cfg(feature = "dynamic-freq")] ultrasound_freq: UltrasoundFreq,
) -> Option<u32> {
    #[cfg(not(feature = "dynamic-freq"))]
    let ultrasound_freq = {
        if !autd3_rs_core::params::ULTRASOUND_FREQ_HZ.is_multiple_of(u32::from(divider.get())) {
            return None;
        }
        UltrasoundFreq::DEFAULT
    };
    samples_per_period_at(divider, freq, ultrasound_freq)
}

fn samples_per_period_at(
    divider: NonZeroU16,
    freq: Freq,
    ultrasound_freq: UltrasoundFreq,
) -> Option<u32> {
    let samples = ultrasound_hz_times_64(ultrasound_freq) as f64
        / (64.0 * f64::from(divider.get()) * f64::from(freq.hz()));
    (samples.is_finite() && (1.0..=f64::from(u32::MAX)).contains(&samples) && is_integer(samples))
        .then(|| samples.round() as u32)
}

pub(crate) fn samples_and_cycles(
    freq: Freq,
    config: SamplingConfig,
    ultrasound_freq: UltrasoundFreq,
) -> Result<(usize, u64), ModulationError> {
    if freq.hz() < 0. || freq.hz().is_nan() {
        return Err(ModulationError::FrequencyNotPositive { hz: freq.hz() });
    }
    if freq.hz() == 0. {
        return Err(ModulationError::FrequencyZero);
    }
    let nyquist = ultrasound_freq.freq().hz() / f32::from(config.divide().get()) / 2.;
    if freq.hz() >= nyquist {
        return Err(ModulationError::FrequencyAboveNyquist {
            hz: freq.hz(),
            nyquist,
        });
    }
    let fd = 64.0 * f64::from(freq.hz()) * f64::from(config.divide().get());
    let fs = ultrasound_hz_times_64(ultrasound_freq);
    ((fs as f64 / fd).floor() as u32..=MOD_BUFFER_SAMPLES as u32)
        .find_map(|n| {
            if !is_integer(fd * f64::from(n)) {
                return None;
            }
            let fnd = (fd * f64::from(n)).round() as u64;
            if !fnd.is_multiple_of(fs) {
                return None;
            }
            Some((n as usize, fnd / fs))
        })
        .ok_or(ModulationError::FrequencyNotRepresentable { hz: freq.hz() })
}

#[cfg(test)]
mod tests {
    use autd3_rs_core::units::Hz;
    use rstest::rstest;

    use super::*;

    #[rstest]
    #[case(true, 0.0)]
    #[case(true, 42.0)]
    #[case(true, 1e12)]
    #[case(false, 2.5)]
    #[case(false, 1e12 + 0.5)]
    #[case(true, 1e12 + 1e-4)]
    fn is_integer_uses_relative_tolerance(#[case] expected: bool, #[case] a: f64) {
        assert_eq!(expected, is_integer(a));
    }

    #[rstest]
    #[case(Some(20), 10, 200 * Hz)]
    #[case(Some(200), 1, 200 * Hz)]
    #[case(Some(8000), 10, 0.5 * Hz)]
    #[case(None, 10, 300 * Hz)]
    #[case(None, 10, 0.1 * Hz)]
    #[case(None, 10, 0 * Hz)]
    #[case(None, 10, -200.0 * Hz)]
    #[case(None, 10, f32::NAN * Hz)]
    #[case(None, 3, 100 * Hz)]
    fn samples_per_period_divides_sampling_rate(
        #[case] expected: Option<u32>,
        #[case] divider: u16,
        #[case] freq: Freq,
    ) {
        assert_eq!(
            expected,
            samples_per_period_at(
                NonZeroU16::new(divider).unwrap(),
                freq,
                UltrasoundFreq::DEFAULT
            )
        );
    }

    #[cfg(not(feature = "dynamic-freq"))]
    #[test]
    fn the_default_build_rejects_a_divider_that_does_not_divide_40_khz() {
        assert_eq!(
            samples_per_period(NonZeroU16::new(3).unwrap(), Freq::from_hz(40000.0 / 12.0)),
            None
        );
        assert_eq!(
            samples_per_period_at(
                NonZeroU16::new(3).unwrap(),
                Freq::from_hz(40000.0 / 12.0),
                UltrasoundFreq::DEFAULT
            ),
            Some(4)
        );
    }

    #[test]
    fn samples_follow_a_non_default_ultrasound_frequency() {
        let uf = UltrasoundFreq::from_ticks_per_ms(20278).unwrap();
        let fs = 20278.0 * 1000.0 / 512.0;
        assert_eq!(
            samples_per_period_at(NonZeroU16::MIN, (fs / 125.0) as f32 * Hz, uf),
            Some(125)
        );
        assert_eq!(samples_per_period_at(NonZeroU16::MIN, 200 * Hz, uf), None);
        let div10 = SamplingConfig::new(NonZeroU16::new(10).unwrap());
        let (n, cycles) = samples_and_cycles(200 * Hz, div10, uf).unwrap();
        assert_eq!((n, cycles), (10139, 512));
        assert!(
            (cycles as f64 * fs / 10.0 / n as f64 - 200.0).abs() < 1e-9,
            "{n} samples carry {cycles} cycles"
        );
    }
}
