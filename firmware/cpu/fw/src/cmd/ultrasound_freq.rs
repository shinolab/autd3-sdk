pub(crate) use autd3_cpu_wire::payload::SetUltrasoundFreqPayload;
use autd3_cpu_wire::value::UltrasoundFreq;

use crate::fpga;
use crate::port::Port;
use crate::proto::Error;

pub(crate) fn handle<P: Port>(
    port: &mut P,
    payload: &[u8],
    fpga_update_locked: bool,
) -> Result<(), Error> {
    let freq = SetUltrasoundFreqPayload::parse(payload)?;
    if !fpga::dynamic_freq_supported(port) {
        return if freq == UltrasoundFreq::DEFAULT {
            Ok(())
        } else {
            Err(Error::FpgaUnsupported)
        };
    }
    let mut clk = fpga::clk(port);
    if freq.ticks_per_ms() == clk.cycle_ticks() && !clk.busy() {
        return Ok(());
    }
    if fpga_update_locked {
        return Err(Error::FpgaUpdateInProgress);
    }
    clk.reconfigure(freq, fpga::FPGA_WAIT_UPDATE_MAX_POLLS)
}

#[cfg(all(test, not(loom)))]
mod tests {
    use crate::cmd::update::UpdateBeginPayload;
    use crate::fpga_params::{
        ADDR_CLK_CYCLE_TICKS, ADDR_CLK_DRP_ADDR, ADDR_CLK_DRP_DATA, ADDR_CLK_DRP_KEEP,
        ADDR_CLK_DRP_LEN, ADDR_FUNCTION_BITS, FunctionBits,
    };
    use crate::proto::Cmd;
    use crate::proto::Error;
    use crate::test_utils::builders::ultrasound_freq;
    use crate::test_utils::mock::{ClkEvent, Frame, Harness};

    #[test]
    fn a_new_frequency_writes_the_drp_table_and_cycle_ticks_then_starts_after_a_barrier() {
        let mut h = Harness::new();
        h.deliver(&ultrasound_freq(20278));
        assert_eq!(h.status(), Error::None);
        let writes = crate::mmcm_drp::drp_writes(
            autd3_cpu_wire::value::UltrasoundFreq::from_ticks_per_ms(20278)
                .unwrap()
                .mmcm()
                .unwrap(),
        );
        let mut expected = std::vec::Vec::new();
        for (i, w) in (0..).zip(writes) {
            expected.push(ClkEvent::Write(ADDR_CLK_DRP_ADDR + i, w.addr));
            expected.push(ClkEvent::Write(ADDR_CLK_DRP_KEEP + i, w.keep));
            expected.push(ClkEvent::Write(ADDR_CLK_DRP_DATA + i, w.data));
        }
        expected.extend([
            ClkEvent::Write(ADDR_CLK_DRP_LEN, 11),
            ClkEvent::Write(ADDR_CLK_CYCLE_TICKS, 20278),
            ClkEvent::Barrier,
            ClkEvent::Start,
        ]);
        assert_eq!(h.port.clk_log, expected);
        assert_eq!(h.port.clk_regs[usize::from(ADDR_CLK_CYCLE_TICKS)], 20278);
    }

    #[test]
    fn the_current_frequency_is_a_no_op() {
        let mut h = Harness::new();
        h.deliver(&ultrasound_freq(20480));
        assert_eq!(h.status(), Error::None);
        assert_eq!(h.port.clk_log, []);
    }

    #[test]
    fn an_unachievable_rate_is_rejected_before_touching_the_fpga() {
        let mut h = Harness::new();
        for k in [20275, 19967, 20993] {
            h.deliver(&ultrasound_freq(k));
            assert_eq!(h.status(), Error::InvalidPayload);
        }
        assert_eq!(h.port.clk_log, []);
    }

    #[test]
    fn a_reconfiguration_that_never_finishes_times_out() {
        let mut h = Harness::new();
        h.port.clk_stuck_busy = true;
        h.deliver(&ultrasound_freq(20278));
        assert_eq!(h.status(), Error::FpgaTimeout);
    }

    #[test]
    fn resending_the_same_frequency_after_a_timeout_waits_for_the_reconfiguration_again() {
        let mut h = Harness::new();
        h.port.clk_stuck_busy = true;
        h.deliver(&ultrasound_freq(20278));
        assert_eq!(h.status(), Error::FpgaTimeout);

        h.deliver(&ultrasound_freq(20278));
        assert_eq!(h.status(), Error::FpgaTimeout);

        h.port.clk_stuck_busy = false;
        h.deliver(&ultrasound_freq(20278));
        assert_eq!(h.status(), Error::None);
    }

    #[test]
    fn during_an_fpga_update_only_the_current_frequency_is_accepted() {
        let mut h = Harness::new();
        h.deliver(&Frame::from_payload(
            Cmd::FpgaUpdateBegin,
            &UpdateBeginPayload {
                length: 100.into(),
                crc32: 0.into(),
            },
        ));
        assert_eq!(h.status(), Error::None);
        h.port.clk_log.clear();

        h.deliver(&ultrasound_freq(20480));
        assert_eq!(h.status(), Error::None);
        h.deliver(&ultrasound_freq(20278));
        assert_eq!(h.status(), Error::FpgaUpdateInProgress);
        assert_eq!(h.port.clk_log, []);
    }

    #[test]
    fn an_fpga_without_dynamic_frequency_accepts_only_the_default() {
        let mut h = Harness::new();
        let bits = FunctionBits::from_bits_retain(h.ctl(ADDR_FUNCTION_BITS) as u8)
            - FunctionBits::DYNAMIC_FREQ;
        h.set_ctl(ADDR_FUNCTION_BITS, u16::from(bits.bits()));
        h.port.clk_regs[usize::from(ADDR_CLK_CYCLE_TICKS)] = 0;

        h.deliver(&ultrasound_freq(20480));
        assert_eq!(h.status(), Error::None);
        h.deliver(&ultrasound_freq(20278));
        assert_eq!(h.status(), Error::FpgaUnsupported);
        assert_eq!(h.port.clk_log, []);
    }
}
