#![allow(clippy::cast_possible_truncation)]

mod common;
#[path = "common/modulation.rs"]
mod modulation;

use autd3_cpu_wire::ModulationBank;
use autd3_cpu_wire::fpga_params::REP_INFINITE;
use autd3_cpu_wire::payload::{GpioInPayload, TransitionModeKind, WriteModPayload};
use autd3_rs_core::protocol::{Cmd, DeviceErrorCode};
use autd3_rs_firmware_emulator::Device;
use zerocopy::IntoBytes;

use common::{NUM_TRANSDUCERS, frame};
use modulation::{activate_modulation_bank, config_modulation};

const ULTRASOUND_PERIOD_NS: u64 = 25_000;
const SAMPLES: [u8; 4] = [10, 20, 30, 40];

fn write_modulation(bank: ModulationBank, samples: &[u8]) -> Vec<u8> {
    let header = WriteModPayload::new(bank, 0, samples.len()).unwrap();
    [header.as_bytes(), samples].concat()
}

#[test]
fn modulation_buffer_and_index_follow_time() {
    let samples = SAMPLES;
    let bank = ModulationBank::B0;
    let divider = 1u16;

    let write = write_modulation(bank, &samples);

    let config = config_modulation(bank, divider, samples.len() as u32, REP_INFINITE);
    let change = activate_modulation_bank(bank, TransitionModeKind::Immediate, 0);

    let mut device = Device::new(NUM_TRANSDUCERS);
    assert_eq!(
        device
            .send(&frame(Cmd::WriteModulationBuffer, &write))
            .status,
        DeviceErrorCode::None
    );
    assert_eq!(
        device.send(&frame(Cmd::ConfigModulation, &config)).status,
        DeviceErrorCode::None
    );
    assert_eq!(
        device
            .send(&frame(Cmd::ActivateModulationBank, &change))
            .status,
        DeviceErrorCode::None
    );

    assert_eq!(samples.len(), device.fpga().modulation_cycle(bank as usize));
    assert_eq!(
        samples.to_vec(),
        device.fpga().modulation_buffer(bank as usize)
    );

    for (i, &expected) in [10u8, 20, 30, 40, 10, 20].iter().enumerate() {
        device
            .fpga_mut()
            .update_with_sys_time(i as u64 * ULTRASOUND_PERIOD_NS);
        assert_eq!(i % 4, device.fpga().current_mod_idx());
        assert_eq!(expected, device.fpga().modulation());
    }
}

#[test]
fn modulation_index_follows_the_configured_ultrasound_frequency() {
    let bank = ModulationBank::B0;
    let write = write_modulation(bank, &SAMPLES);
    let config = config_modulation(bank, 1, SAMPLES.len() as u32, REP_INFINITE);
    let change = activate_modulation_bank(bank, TransitionModeKind::Immediate, 0);

    let mut device = Device::new(NUM_TRANSDUCERS);
    assert_eq!(
        device
            .send(&frame(Cmd::SetUltrasoundFreq, &20278u16.to_le_bytes()))
            .status,
        DeviceErrorCode::None
    );
    assert_eq!(device.fpga().ticks_per_ms(), 20278);
    for (cmd, payload) in [
        (Cmd::WriteModulationBuffer, write.as_slice()),
        (Cmd::ConfigModulation, config.as_bytes()),
        (Cmd::ActivateModulationBank, change.as_bytes()),
    ] {
        assert_eq!(
            device.send(&frame(cmd, payload)).status,
            DeviceErrorCode::None
        );
    }

    let period_ns = 512_000_000 / 20278 + 1;
    for i in 0..6u64 {
        device.fpga_mut().update_with_sys_time(i * period_ns);
        assert_eq!(i as usize % 4, device.fpga().current_mod_idx());
    }
    device.fpga_mut().update_with_sys_time(4 * 25_000);
    assert_eq!(3, device.fpga().current_mod_idx());
}

#[test]
fn modulation_finite_loop_stops_after_rep() {
    let samples = SAMPLES;
    let bank = ModulationBank::B1;
    let divider = 1u16;
    let rep = 1u16;

    let write = write_modulation(bank, &samples);

    let config = config_modulation(bank, divider, samples.len() as u32, rep);
    let change = activate_modulation_bank(bank, TransitionModeKind::SyncIdx, 0);

    let mut device = Device::new(NUM_TRANSDUCERS);
    device.send(&frame(Cmd::WriteModulationBuffer, &write));
    device.send(&frame(Cmd::ConfigModulation, &config));
    device.send(&frame(Cmd::ActivateModulationBank, &change));

    let mut indices = Vec::new();
    for i in 0..24u64 {
        device
            .fpga_mut()
            .update_with_sys_time(i * ULTRASOUND_PERIOD_NS);
        indices.push(device.fpga().current_mod_idx());
    }

    assert_eq!(*indices.last().unwrap(), samples.len() - 1, "{indices:?}");
    assert!(
        indices.windows(2).rev().take(4).all(|w| w[0] == w[1]),
        "playback must be stopped (index frozen): {indices:?}"
    );
}

#[test]
fn a_sys_time_transition_in_the_past_is_accepted() {
    let samples = SAMPLES;
    let bank = ModulationBank::B1;

    let write = write_modulation(bank, &samples);

    let config = config_modulation(bank, 1, samples.len() as u32, 3);

    let sys_time = 1_000_000_000u64;
    let change = activate_modulation_bank(bank, TransitionModeKind::SysTime, sys_time - 1);

    let mut device = Device::new(NUM_TRANSDUCERS);
    device.send(&frame(Cmd::WriteModulationBuffer, &write));
    device.send(&frame(Cmd::ConfigModulation, &config));
    device.fpga_mut().update_with_sys_time(sys_time);

    assert_eq!(
        device
            .send(&frame(Cmd::ActivateModulationBank, &change))
            .status,
        DeviceErrorCode::None,
    );
}

#[test]
fn gpio_transition_waits_for_emulated_gpio_in() {
    const GPIO_IN_PIN: u64 = 0;

    let samples = SAMPLES;
    let bank = ModulationBank::B1;

    let write = write_modulation(bank, &samples);

    let config = config_modulation(bank, 1, samples.len() as u32, 1);
    let change = activate_modulation_bank(bank, TransitionModeKind::Gpio, GPIO_IN_PIN);

    let mut device = Device::new(NUM_TRANSDUCERS);
    device.send(&frame(Cmd::WriteModulationBuffer, &write));
    device.send(&frame(Cmd::ConfigModulation, &config));
    assert_eq!(
        device
            .send(&frame(Cmd::ActivateModulationBank, &change))
            .status,
        DeviceErrorCode::None
    );

    for i in 1..8u64 {
        device
            .fpga_mut()
            .update_with_sys_time(i * ULTRASOUND_PERIOD_NS);
    }
    assert_eq!(
        0,
        device.fpga().current_mod_bank(),
        "GPIO-in is low: the bank must not switch"
    );

    let gpio_in = GpioInPayload {
        values: [true, false, false, false],
    };
    assert_eq!(
        device
            .send(&frame(Cmd::EmulateGpioIn, gpio_in.as_bytes()))
            .status,
        DeviceErrorCode::None
    );
    for i in 8..16u64 {
        device
            .fpga_mut()
            .update_with_sys_time(i * ULTRASOUND_PERIOD_NS);
    }
    assert_eq!(
        bank as usize,
        device.fpga().current_mod_bank(),
        "EmulateGpioIn asserted the pin: the bank must switch"
    );
}
