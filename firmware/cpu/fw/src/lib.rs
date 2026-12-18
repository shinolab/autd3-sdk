#![no_std]
#![allow(clippy::cast_possible_truncation)]

#[cfg(test)]
extern crate std;

mod app;
mod cmd;
pub mod fpga;
pub mod fpga_params;
mod mmcm_drp;
pub mod net;
pub mod port;
pub mod proto;
pub mod ptp;
mod sync;
#[cfg(all(test, not(loom)))]
mod test_utils;
mod utils;
pub mod version;

pub use app::Cpu;
pub use autd3_cpu_wire::{udp, update};
pub use port::Port;
pub use version::{FW_VERSION_MAJOR, FW_VERSION_MINOR, FW_VERSION_PATCH};
