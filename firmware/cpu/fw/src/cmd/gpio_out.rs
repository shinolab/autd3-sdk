pub(crate) use autd3_cpu_wire::payload::GpioOutPayload;

use crate::fpga;
use crate::fpga_params::{ADDR_DEBUG_VALUE0_0, CtlFlags, GpioOutType};
use crate::port::Port;
use crate::proto::Error;

fn us_to_periods(us: u64, ticks_per_ms: u16) -> u64 {
    let k = u64::from(ticks_per_ms);
    us / 512_000 * k + us % 512_000 * k / 512_000
}

pub(crate) fn handle<P: Port>(port: &mut P, payload: &[u8]) -> Result<(), Error> {
    const VALUE_MASK: u64 = 0x00FF_FFFF_FFFF_FFFF;
    let p = GpioOutPayload::parse(payload)?;
    let sys_time_eq = |value: u64| (value >> 56) as u8 == GpioOutType::SysTimeEq.as_u8();
    let ticks_per_ms = if p.values.iter().any(|v| sys_time_eq(v.get())) {
        fpga::cycle_ticks(port)
    } else {
        0
    };
    let mut ctl = fpga::controller(port);
    for (i, value) in p.values.iter().enumerate() {
        let value = value.get();
        let value = if sys_time_eq(value) {
            (value & !VALUE_MASK) | (us_to_periods(value & VALUE_MASK, ticks_per_ms) & VALUE_MASK)
        } else {
            value
        };
        ctl.write_u64(ADDR_DEBUG_VALUE0_0 + 4 * i as u16, value);
    }
    ctl.set_and_wait_update(CtlFlags::DEBUG_SET, fpga::FPGA_WAIT_UPDATE_MAX_POLLS)
}

#[cfg(all(test, not(loom)))]
mod tests {
    use std::vec;
    use std::vec::Vec;

    use crate::fpga_params::{ADDR_CLK_CYCLE_TICKS, ADDR_DEBUG_VALUE0_0, CtlFlags, GpioOutType};
    use crate::proto::Error;
    use crate::test_utils::builders::gpio_out;
    use crate::test_utils::mock::Harness;

    fn debug_value(h: &Harness, index: u16) -> u64 {
        (0..4u16).fold(0, |acc, w| {
            acc | (u64::from(h.ctl(ADDR_DEBUG_VALUE0_0 + index * 4 + w)) << (16 * w))
        })
    }

    #[test]
    fn a_sys_time_in_microseconds_is_written_as_an_ultrasound_period_index() {
        let tag = u64::from(GpioOutType::SysTimeEq.as_u8()) << 56;
        let us = 1_765_000_000_123_456u64;
        let values: Vec<u64> = vec![tag + 1_000_000, tag + us, 0x0102_0304_0506_0708, tag];
        let mut h = Harness::new();
        h.deliver(&gpio_out(&values));
        assert_eq!(h.status(), Error::None);
        assert_eq!(debug_value(&h, 0), tag + 40_000);
        assert_eq!(
            debug_value(&h, 1),
            tag + (u128::from(us) * 20480 / 512_000) as u64
        );
        assert_eq!(debug_value(&h, 2), 0x0102_0304_0506_0708);
        assert_eq!(debug_value(&h, 3), tag);

        h.port.clk_regs[usize::from(ADDR_CLK_CYCLE_TICKS)] = 20278;
        h.deliver(&gpio_out(&values));
        assert_eq!(h.status(), Error::None);
        assert_eq!(debug_value(&h, 0), tag + 39_605);
        assert_eq!(
            debug_value(&h, 1),
            tag + (u128::from(us) * 20278 / 512_000) as u64
        );
    }

    #[test]
    fn gpio_out_writes_debug_values_and_latches() {
        let mut h = Harness::new();
        let latches_at_boot = h.latch_count(CtlFlags::DEBUG_SET);
        let values: Vec<u64> = vec![
            0x0102_0304_0506_0708,
            0x1112_1314_1516_1718,
            0x2122_2324_2526_2728,
            0x3132_3334_3536_3738,
        ];
        h.deliver(&gpio_out(&values));
        assert_eq!(h.status(), Error::None);
        for (v, value) in values.iter().enumerate() {
            for w in 0..4u32 {
                let expect = ((value >> (16 * w)) & 0xFFFF) as u16;
                let addr = ADDR_DEBUG_VALUE0_0 + (v as u16) * 4 + (w as u16);
                assert_eq!(h.ctl(addr), expect);
            }
        }
        assert_eq!(h.latch_count(CtlFlags::DEBUG_SET), latches_at_boot + 1);
    }
}
