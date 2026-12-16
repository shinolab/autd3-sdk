#![allow(clippy::cast_possible_truncation, clippy::cast_sign_loss)]

use core::time::Duration;

use super::freq::{Freq, Hz};

const TICKS_PER_MS_MIN: u16 = 19968;
const TICKS_PER_MS_MAX: u16 = 20992;

#[derive(Debug, PartialEq, Clone, thiserror::Error)]
#[non_exhaustive]
pub enum UltrasoundFreqError {
    #[error("Ultrasound frequency ({0:?}) is out of range ([{1:?}, {2:?}])")]
    OutOfRange(Freq, Freq, Freq),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct MmcmConfig {
    pub divclk_divide: u8,
    pub clkfbout_mult: u8,
    pub clkfbout_frac: u16,
    pub clkout0_divide: u8,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct UltrasoundFreq {
    ticks_per_ms: u16,
}

impl Default for UltrasoundFreq {
    fn default() -> Self {
        Self::DEFAULT
    }
}

impl UltrasoundFreq {
    pub const DEFAULT: Self = Self {
        ticks_per_ms: 20480,
    };

    pub fn new(freq: Freq) -> Result<Self, UltrasoundFreqError> {
        let min = Self::hz_of(TICKS_PER_MS_MIN) * Hz;
        let max = Self::hz_of(TICKS_PER_MS_MAX) * Hz;
        if !(min..=max).contains(&freq) {
            return Err(UltrasoundFreqError::OutOfRange(freq, min, max));
        }
        let ideal = f64::from(freq.hz()) * 512.0 / 1000.0;
        let below = ideal as u16;
        let candidates = (0..=TICKS_PER_MS_MAX - TICKS_PER_MS_MIN).flat_map(|d| {
            [below.checked_sub(d), below.checked_add(d + 1)]
                .into_iter()
                .flatten()
        });
        let nearest = candidates
            .filter_map(Self::from_ticks_per_ms)
            .take(2)
            .min_by(|a, b| {
                (f64::from(a.ticks_per_ms) - ideal)
                    .abs()
                    .total_cmp(&(f64::from(b.ticks_per_ms) - ideal).abs())
            });
        Ok(nearest.unwrap_or(Self::DEFAULT))
    }

    #[must_use]
    pub fn from_ticks_per_ms(ticks_per_ms: u16) -> Option<Self> {
        let freq = Self { ticks_per_ms };
        ((TICKS_PER_MS_MIN..=TICKS_PER_MS_MAX).contains(&ticks_per_ms) && freq.mmcm().is_some())
            .then_some(freq)
    }

    #[must_use]
    pub const fn ticks_per_ms(self) -> u16 {
        self.ticks_per_ms
    }

    fn hz_of(ticks_per_ms: u16) -> f32 {
        f32::from(ticks_per_ms) * 1000.0 / 512.0
    }

    #[must_use]
    pub fn freq(self) -> Freq {
        Self::hz_of(self.ticks_per_ms) * Hz
    }

    #[must_use]
    pub const fn period(self) -> Duration {
        self.periods(1)
    }

    #[must_use]
    pub const fn periods(self, n: u32) -> Duration {
        let k = self.ticks_per_ms as u64;
        Duration::from_nanos((n as u64 * 512_000_000 + k / 2) / k)
    }

    #[must_use]
    pub fn mmcm(self) -> Option<MmcmConfig> {
        let k = u64::from(self.ticks_per_ms);
        let mut best: Option<(u64, u64, u64, MmcmConfig)> = None;
        for divclk in 1..=2u64 {
            for mult8 in 16..=512u64 {
                let vco_units = if divclk == 1 { mult8 * 2 } else { mult8 };
                if !(375..=750).contains(&vco_units) {
                    continue;
                }
                let below = 3200 * mult8 / (k * divclk);
                for out0 in [below, below + 1] {
                    if !(1..=128).contains(&out0) {
                        continue;
                    }
                    let err = (3200 * mult8).abs_diff(k * divclk * out0);
                    let den = k * divclk * out0;
                    let vco_dist = vco_units.abs_diff(640);
                    let better = best.is_none_or(|(e, d, v, _)| {
                        err * d < e * den || (err * d == e * den && vco_dist < v)
                    });
                    if better {
                        best = Some((
                            err,
                            den,
                            vco_dist,
                            MmcmConfig {
                                divclk_divide: divclk as u8,
                                clkfbout_mult: (mult8 / 8) as u8,
                                clkfbout_frac: (mult8 % 8) as u16 * 125,
                                clkout0_divide: out0 as u8,
                            },
                        ));
                    }
                }
            }
        }
        best.filter(|&(err, den, _, _)| err * 10_000 <= den)
            .map(|(_, _, _, config)| config)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::value::kHz;

    fn achievable() -> Vec<u16> {
        (TICKS_PER_MS_MIN..=TICKS_PER_MS_MAX)
            .filter(|&k| UltrasoundFreq::from_ticks_per_ms(k).is_some())
            .collect()
    }

    fn mmcm_hz(config: MmcmConfig) -> f64 {
        let mult = f64::from(config.clkfbout_mult) + f64::from(config.clkfbout_frac) / 1000.0;
        25.6e6 * mult / f64::from(config.divclk_divide) / f64::from(config.clkout0_divide)
    }

    #[test]
    fn the_default_is_the_static_clock_configuration() {
        assert_eq!(UltrasoundFreq::DEFAULT.ticks_per_ms(), 20480);
        assert_eq!(UltrasoundFreq::default(), UltrasoundFreq::DEFAULT);
        assert_eq!(UltrasoundFreq::DEFAULT.freq(), 40 * kHz);
        assert_eq!(UltrasoundFreq::DEFAULT.period(), Duration::from_micros(25));
        assert_eq!(
            UltrasoundFreq::DEFAULT.mmcm(),
            Some(MmcmConfig {
                divclk_divide: 1,
                clkfbout_mult: 40,
                clkfbout_frac: 0,
                clkout0_divide: 50,
            })
        );
        assert_eq!(UltrasoundFreq::new(40 * kHz), Ok(UltrasoundFreq::DEFAULT));
    }

    #[test]
    fn every_achievable_rate_keeps_the_mmcm_within_100_ppm_and_its_limits() {
        let ks = achievable();
        assert_eq!(ks.len(), 907);
        assert_eq!(ks.first(), Some(&TICKS_PER_MS_MIN));
        assert_eq!(ks.last(), Some(&TICKS_PER_MS_MAX));
        assert_eq!(ks.windows(2).map(|w| w[1] - w[0]).max(), Some(24));
        for k in ks {
            let config = UltrasoundFreq { ticks_per_ms: k }.mmcm().unwrap();
            let target = f64::from(k) * 1000.0;
            assert!((mmcm_hz(config) - target).abs() / target <= 100e-6, "{k}");
            let mult = f64::from(config.clkfbout_mult) + f64::from(config.clkfbout_frac) / 1000.0;
            let vco = 25.6e6 * mult / f64::from(config.divclk_divide);
            assert!((600e6..=1200e6).contains(&vco), "{k}");
            assert!((2.0..=64.0).contains(&mult), "{k}");
            assert_eq!(config.clkfbout_frac % 125, 0);
        }
    }

    #[test]
    fn a_frequency_rounds_to_the_nearest_achievable_rate() {
        let f = UltrasoundFreq::new(39.6 * kHz).unwrap();
        assert_eq!(f.ticks_per_ms(), 20278);
        assert_eq!(UltrasoundFreq::from_ticks_per_ms(20275), None);
        let ks = achievable();
        for hz in (39000..=41000).step_by(7) {
            let f = UltrasoundFreq::new(hz as f32 * Hz).unwrap();
            let ideal = f64::from(hz) * 0.512;
            let best = ks
                .iter()
                .map(|&k| (f64::from(k) - ideal).abs())
                .fold(f64::INFINITY, f64::min);
            assert!(
                ((f64::from(f.ticks_per_ms()) - ideal).abs() - best).abs() < 1e-9,
                "{hz}"
            );
        }
    }

    #[test]
    fn a_frequency_out_of_range_is_rejected() {
        for hz in [38999.0, 41001.0, 0.0, -40000.0, f32::NAN, f32::INFINITY] {
            assert!(matches!(
                UltrasoundFreq::new(hz * Hz),
                Err(UltrasoundFreqError::OutOfRange(..))
            ));
        }
        assert_eq!(
            UltrasoundFreq::new(39 * kHz).map(UltrasoundFreq::ticks_per_ms),
            Ok(19968)
        );
        assert_eq!(
            UltrasoundFreq::new(41 * kHz).map(UltrasoundFreq::ticks_per_ms),
            Ok(20992)
        );
        assert_eq!(UltrasoundFreq::from_ticks_per_ms(19967), None);
        assert_eq!(UltrasoundFreq::from_ticks_per_ms(20993), None);
    }

    #[test]
    fn periods_round_the_exact_multiple_to_nanoseconds() {
        let f = UltrasoundFreq::from_ticks_per_ms(20278).unwrap();
        assert_eq!(f.period(), Duration::from_nanos(25249));
        assert_eq!(f.periods(10), Duration::from_nanos(252_490));
        assert_eq!(f.periods(3), Duration::from_nanos(75_747));
        assert_eq!(
            UltrasoundFreq::DEFAULT.periods(u32::from(u16::MAX)),
            Duration::from_micros(25 * 65535)
        );
    }
}
