use autd3_rs_core::common::{Length, Velocity};
use autd3_rs_core::value::UltrasoundFreq;

#[must_use]
pub fn wavelength(
    sound_speed: Velocity,
    #[cfg(feature = "dynamic-freq")] ultrasound_freq: UltrasoundFreq,
) -> Length {
    #[cfg(not(feature = "dynamic-freq"))]
    let ultrasound_freq = UltrasoundFreq::DEFAULT;
    wavelength_at(sound_speed, ultrasound_freq)
}

fn wavelength_at(sound_speed: Velocity, ultrasound_freq: UltrasoundFreq) -> Length {
    Length::from_mm(sound_speed.mm_s() / ultrasound_freq.freq().hz())
}

#[cfg(test)]
mod tests {
    use super::*;
    use autd3_rs_core::units::{m, s};

    #[test]
    fn wavelength_in_air_is_8_5_mm() {
        approx::assert_abs_diff_eq!(
            wavelength_at(340.0 * m / s, UltrasoundFreq::DEFAULT).mm(),
            8.5,
            epsilon = 1e-4
        );
    }

    #[test]
    fn wavelength_follows_the_ultrasound_frequency() {
        let freq = UltrasoundFreq::from_ticks_per_ms(20278).unwrap();
        approx::assert_abs_diff_eq!(
            wavelength_at(340.0 * m / s, freq).mm(),
            340_000.0 / (20278.0 * 1000.0 / 512.0),
            epsilon = 1e-4
        );
    }
}
