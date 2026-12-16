#![allow(
    clippy::cast_possible_truncation,
    clippy::cast_sign_loss,
    clippy::cast_lossless
)]

use core::{num::NonZeroU16, time::Duration};

use super::freq::{Freq, Hz};
use super::ultrasound_freq::UltrasoundFreq;

#[derive(Debug, PartialEq, Clone, thiserror::Error)]
#[non_exhaustive]
pub enum SamplingConfigError {
    #[error("Sampling frequency ({0:?}) must divide the ultrasound frequency")]
    FreqInvalid(Freq),
    #[error("Sampling period ({0:?}) must be a multiple of the ultrasound period")]
    PeriodInvalid(Duration),
    #[error("Sampling frequency ({0:?}) is out of range ([{1:?}, {2:?}])")]
    FreqOutOfRange(Freq, Freq, Freq),
    #[error("Sampling period ({0:?}) is out of range ([{1:?}, {2:?}])")]
    PeriodOutOfRange(Duration, Duration, Duration),
}

fn at_least_one(value: u16) -> NonZeroU16 {
    NonZeroU16::new(value).unwrap_or(NonZeroU16::MIN)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct SamplingConfig(NonZeroU16);

impl SamplingConfig {
    #[cfg(not(feature = "dynamic-freq"))]
    pub const FREQ_40K: Self = Self(NonZeroU16::MIN);
    #[cfg(not(feature = "dynamic-freq"))]
    pub const FREQ_4K: Self = Self(NonZeroU16::new(10).unwrap());

    #[must_use]
    pub const fn new(divide: NonZeroU16) -> Self {
        Self(divide)
    }

    pub fn from_freq(
        freq: Freq,
        #[cfg(feature = "dynamic-freq")] ultrasound_freq: UltrasoundFreq,
    ) -> Result<Self, SamplingConfigError> {
        #[cfg(not(feature = "dynamic-freq"))]
        let ultrasound_freq = UltrasoundFreq::DEFAULT;
        Self::from_freq_at(freq, ultrasound_freq)
    }

    pub fn from_period(
        period: Duration,
        #[cfg(feature = "dynamic-freq")] ultrasound_freq: UltrasoundFreq,
    ) -> Result<Self, SamplingConfigError> {
        #[cfg(not(feature = "dynamic-freq"))]
        let ultrasound_freq = UltrasoundFreq::DEFAULT;
        Self::from_period_at(period, ultrasound_freq)
    }

    #[must_use]
    pub const fn divide(self) -> NonZeroU16 {
        self.0
    }

    #[must_use]
    pub fn freq(self, #[cfg(feature = "dynamic-freq")] ultrasound_freq: UltrasoundFreq) -> Freq {
        #[cfg(not(feature = "dynamic-freq"))]
        let ultrasound_freq = UltrasoundFreq::DEFAULT;
        self.freq_at(ultrasound_freq)
    }

    #[must_use]
    pub const fn period(
        self,
        #[cfg(feature = "dynamic-freq")] ultrasound_freq: UltrasoundFreq,
    ) -> Duration {
        #[cfg(not(feature = "dynamic-freq"))]
        let ultrasound_freq = UltrasoundFreq::DEFAULT;
        self.period_at(ultrasound_freq)
    }

    fn from_freq_at(
        freq: Freq,
        ultrasound_freq: UltrasoundFreq,
    ) -> Result<Self, SamplingConfigError> {
        let freq_max = ultrasound_freq.freq();
        let freq_min = freq_max / u16::MAX as f32;
        if !(freq_min..=freq_max).contains(&freq) {
            return Err(SamplingConfigError::FreqOutOfRange(
                freq, freq_min, freq_max,
            ));
        }
        let divide = ultrasound_freq.ticks_per_ms() as f64 * 1000.0 / 512.0 / freq.hz() as f64;
        let nearest = (divide + 0.5) as u16;
        if (divide - f64::from(nearest)).abs() > f64::from(nearest) * f32::EPSILON as f64 * 4.0 {
            return Err(SamplingConfigError::FreqInvalid(freq));
        }
        Ok(Self(at_least_one(nearest)))
    }

    fn from_period_at(
        period: Duration,
        ultrasound_freq: UltrasoundFreq,
    ) -> Result<Self, SamplingConfigError> {
        let period_min = ultrasound_freq.period();
        let period_max = ultrasound_freq.periods(u32::from(u16::MAX));
        if !(period_min..=period_max).contains(&period) {
            return Err(SamplingConfigError::PeriodOutOfRange(
                period, period_min, period_max,
            ));
        }
        let k = u128::from(ultrasound_freq.ticks_per_ms());
        let divide = ((period.as_nanos() * k + 256_000_000) / 512_000_000) as u16;
        if ultrasound_freq.periods(u32::from(divide)) != period {
            return Err(SamplingConfigError::PeriodInvalid(period));
        }
        Ok(Self(at_least_one(divide)))
    }

    fn freq_at(self, ultrasound_freq: UltrasoundFreq) -> Freq {
        ultrasound_freq.ticks_per_ms() as f32 * 1000.0 / 512.0 / self.0.get() as f32 * Hz
    }

    const fn period_at(self, ultrasound_freq: UltrasoundFreq) -> Duration {
        ultrasound_freq.periods(self.0.get() as u32)
    }
}

#[cfg(test)]
mod tests {
    use rstest::rstest;

    use super::*;
    use crate::value::kHz;

    const F40K: UltrasoundFreq = UltrasoundFreq::DEFAULT;

    fn f39k6() -> UltrasoundFreq {
        UltrasoundFreq::from_ticks_per_ms(20278).unwrap()
    }

    fn div(v: u16) -> SamplingConfig {
        SamplingConfig::new(NonZeroU16::new(v).unwrap())
    }

    #[rstest]
    #[case(1, SamplingConfig::new(NonZeroU16::MIN))]
    #[case(u16::MAX, SamplingConfig::new(NonZeroU16::MAX))]
    #[case(10, div(10))]
    fn a_divider_is_taken_as_is(#[case] expected: u16, #[case] config: SamplingConfig) {
        assert_eq!(expected, config.divide().get());
    }

    #[rstest]
    #[case(div(1), 40000. * Hz)]
    #[case(div(10), 4000. * Hz)]
    #[case(div(10), 4000 * Hz)]
    #[case(div(1), 40 * kHz)]
    fn a_frequency_dividing_the_ultrasound_frequency_is_accepted(
        #[case] expected: SamplingConfig,
        #[case] freq: Freq,
    ) {
        assert_eq!(Ok(expected), SamplingConfig::from_freq_at(freq, F40K));
    }

    #[rstest]
    #[case(39999. * Hz)]
    #[case(39999 * Hz)]
    fn a_frequency_not_dividing_the_ultrasound_frequency_is_rejected(#[case] freq: Freq) {
        assert_eq!(
            Err(SamplingConfigError::FreqInvalid(freq)),
            SamplingConfig::from_freq_at(freq, F40K)
        );
    }

    #[rstest]
    #[case(80000.)]
    #[case(-40000.)]
    #[case(-4000.)]
    #[case(-0.)]
    #[case(0.)]
    #[case(f32::NEG_INFINITY)]
    #[case(f32::INFINITY)]
    #[case(f32::NAN)]
    fn a_frequency_out_of_range_is_rejected(#[case] hz: f32) {
        assert!(matches!(
            SamplingConfig::from_freq_at(hz * Hz, F40K),
            Err(SamplingConfigError::FreqOutOfRange(..))
        ));
    }

    #[rstest]
    #[case(Ok(6), 6666.667)]
    #[case(Ok(7), 5714.286)]
    #[case(Err(SamplingConfigError::FreqInvalid(6666.7 * Hz)), 6666.7)]
    fn a_frequency_near_a_divider_takes_that_divider(
        #[case] expected: Result<u16, SamplingConfigError>,
        #[case] hz: f32,
    ) {
        assert_eq!(
            expected,
            SamplingConfig::from_freq_at(hz * Hz, F40K).map(|c| c.divide().get())
        );
    }

    #[test]
    fn every_divider_survives_the_round_trip_through_its_frequency() {
        for f in [F40K, f39k6()] {
            (1..=u16::MAX).for_each(|d| {
                let config = div(d);
                assert_eq!(
                    SamplingConfig::from_freq_at(config.freq_at(f), f),
                    Ok(config)
                );
            });
        }
    }

    #[test]
    fn every_divider_survives_the_round_trip_through_its_period() {
        for f in [F40K, f39k6()] {
            (1..=u16::MAX).for_each(|d| {
                let config = div(d);
                assert_eq!(
                    SamplingConfig::from_period_at(config.period_at(f), f),
                    Ok(config)
                );
            });
        }
    }

    #[test]
    fn a_frequency_between_two_dividers_is_rejected() {
        let f = f39k6();
        (1..u16::MAX).for_each(|d| {
            let between = (f.freq().hz() as f64 / (d as f64 + 0.5)) as f32 * Hz;
            assert_eq!(
                SamplingConfig::from_freq_at(between, f),
                Err(SamplingConfigError::FreqInvalid(between))
            );
        });
    }

    #[rstest]
    #[case(Ok(div(1)), Duration::from_micros(25))]
    #[case(Ok(div(10)), Duration::from_micros(250))]
    #[case(
        Err(SamplingConfigError::PeriodOutOfRange(
            Duration::from_nanos(12_500),
            Duration::from_micros(25),
            Duration::from_micros(25 * 65535)
        )),
        Duration::from_nanos(12_500)
    )]
    #[case(
        Err(SamplingConfigError::PeriodInvalid(Duration::from_nanos(50_001))),
        Duration::from_nanos(50_001)
    )]
    fn a_period_must_be_a_multiple_of_the_ultrasound_period(
        #[case] expected: Result<SamplingConfig, SamplingConfigError>,
        #[case] period: Duration,
    ) {
        assert_eq!(expected, SamplingConfig::from_period_at(period, F40K));
    }

    #[test]
    fn a_period_is_compared_after_rounding_to_nanoseconds() {
        let f = f39k6();
        assert_eq!(
            SamplingConfig::from_period_at(Duration::from_nanos(252_490), f),
            Ok(div(10))
        );
        assert_eq!(
            SamplingConfig::from_period_at(Duration::from_nanos(252_491), f),
            Err(SamplingConfigError::PeriodInvalid(Duration::from_nanos(
                252_491
            )))
        );
    }

    #[rstest]
    #[case(40000. * Hz, Duration::from_micros(25), div(1))]
    #[case(4000. * Hz, Duration::from_micros(250), div(10))]
    fn freq_and_period(
        #[case] freq: Freq,
        #[case] period: Duration,
        #[case] config: SamplingConfig,
    ) {
        assert_eq!(freq, config.freq_at(F40K));
        assert_eq!(period, config.period_at(F40K));
    }

    #[cfg(not(feature = "dynamic-freq"))]
    #[test]
    fn the_default_build_converts_at_40_khz() {
        assert_eq!(SamplingConfig::FREQ_40K, div(1));
        assert_eq!(SamplingConfig::FREQ_4K, div(10));
        assert_eq!(SamplingConfig::from_freq(4 * kHz), Ok(div(10)));
        assert_eq!(
            SamplingConfig::from_period(Duration::from_micros(250)),
            Ok(div(10))
        );
        assert_eq!(div(10).freq(), 4000. * Hz);
        assert_eq!(div(10).period(), Duration::from_micros(250));
    }

    #[cfg(feature = "dynamic-freq")]
    #[test]
    fn the_dynamic_freq_build_converts_at_the_given_frequency() {
        let f = f39k6();
        assert_eq!(
            SamplingConfig::from_freq(div(10).freq_at(f), f),
            Ok(div(10))
        );
        assert_eq!(
            SamplingConfig::from_period(Duration::from_nanos(252_490), f),
            Ok(div(10))
        );
        assert_eq!(div(10).freq(f), div(10).freq_at(f));
        assert_eq!(div(10).period(f), Duration::from_nanos(252_490));
    }

    #[test]
    fn err_display() {
        assert_eq!(
            "Sampling frequency (39999 Hz) must divide the ultrasound frequency",
            format!("{}", SamplingConfigError::FreqInvalid(39999. * Hz))
        );
    }
}
