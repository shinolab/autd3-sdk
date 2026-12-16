#[cfg(not(feature = "dynamic-freq"))]
pub const ULTRASOUND_FREQ_HZ: u32 = 40000;
#[cfg(not(feature = "dynamic-freq"))]
pub const FPGA_CLK_FREQ_HZ: u32 = 20_480_000;

pub const MOD_BUFFER_SAMPLES: usize = autd3_cpu_wire::fpga_params::MOD_BUFFER_SAMPLES;

pub use autd3_cpu_wire::layout::{BUFFER_SIZE_MIN, FOCUS_WORDS, MAX_FOCI_TOTAL};

pub const EMISSION_MAX_INDICES: usize = autd3_cpu_wire::fpga_params::EMISSION_MAX_INDICES as usize;

pub const NUM_FOCI_MAX: u8 = autd3_cpu_wire::fpga_params::NUM_FOCI_MAX;

pub use autd3_cpu_wire::payload::{
    SILENCER_DEFAULT_COMPLETION_STEPS_INTENSITY, SILENCER_DEFAULT_COMPLETION_STEPS_PHASE,
};
