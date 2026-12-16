use autd3_cpu_wire::udp::SYNC_CYCLE_NS;
use autd3_cpu_wire::value::SysTime;

use crate::cmd::cpu_config::CpuConfig;
use crate::fpga;
use crate::fpga_params::{ADDR_SYNC_TIME_0, CtlFlags};
use crate::port::Port;
use crate::proto::Error;

pub(crate) fn handle<P: Port>(port: &mut P, config: &CpuConfig) -> Result<(), Error> {
    let ticks_per_ms = fpga::cycle_ticks(port);
    let next_edge = port
        .next_sync_edge(config.sync_guard.as_nanos() as u32)
        .ok_or(Error::SyncNotReady)?
        .get();
    let mut polls_left = fpga::FPGA_WAIT_UPDATE_MAX_POLLS.get();
    while port
        .sys_time()
        .ok_or(Error::SyncNotReady)?
        .saturating_add(u64::from(SYNC_CYCLE_NS))
        <= next_edge
    {
        polls_left -= 1;
        if polls_left == 0 {
            return Err(Error::SyncNotReady);
        }
    }
    let mut ctl = fpga::controller(port);
    ctl.write_u64(
        ADDR_SYNC_TIME_0,
        SysTime::from_nanos(next_edge).fpga_ticks(ticks_per_ms),
    );
    ctl.set_and_wait_update(CtlFlags::SYNC_SET, fpga::FPGA_WAIT_UPDATE_MAX_POLLS)?;
    let latched_at = port.sys_time().ok_or(Error::SyncNotReady)?;
    if latched_at < next_edge {
        Ok(())
    } else {
        Err(Error::SyncMissed)
    }
}

#[cfg(all(test, not(loom)))]
mod tests {
    use core::num::NonZeroU64;

    use crate::fpga_params::{ADDR_CLK_CYCLE_TICKS, ADDR_SYNC_TIME_0, CtlFlags};
    use crate::proto::{Cmd, Error, FRAME_BYTES_MAX, REPLY_DATA_BYTES_MAX};
    use crate::test_utils::mock::{Frame, Harness};

    const _: () = assert!(FRAME_BYTES_MAX == 1448);
    const _: () = assert!(REPLY_DATA_BYTES_MAX == 40);

    const EDGE: u64 = 1_700_000_000_123_000_000;
    const CYCLE: u64 = 1_000_000;

    fn harness(edges: &[Option<u64>], sys_time_reads: &[Option<u64>]) -> Harness {
        let mut h = Harness::new();
        h.port.next_sync_edges = edges.iter().map(|e| e.and_then(NonZeroU64::new)).collect();
        h.port.sys_time_reads = sys_time_reads.iter().copied().collect();
        h
    }

    fn assert_sync_time(h: &Harness, edge_ns: u64) {
        let ticks = edge_ns / 3125 * 64;
        for i in 0..4 {
            assert_eq!(h.ctl(ADDR_SYNC_TIME_0 + i), (ticks >> (16 * i)) as u16);
        }
    }

    #[test]
    fn synchronize_writes_next_sync_edge_in_sys_time_ticks_and_latches() {
        let mut h = harness(&[Some(EDGE)], &[Some(EDGE - 250_000), Some(EDGE - 240_000)]);

        h.deliver(&Frame::new(Cmd::Synchronize));

        assert_eq!(h.processed(), 1);
        assert_eq!(h.status(), Error::None);
        assert_eq!(h.ctl(ADDR_SYNC_TIME_0), 0x7000);
        assert_eq!(h.ctl(ADDR_SYNC_TIME_0 + 1), 0xB0A6);
        assert_eq!(h.ctl(ADDR_SYNC_TIME_0 + 2), 0xB0F7);
        assert_eq!(h.ctl(ADDR_SYNC_TIME_0 + 3), 0x007B);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 1);
        assert!(!h.ctl_flags().contains(CtlFlags::SYNC_SET));
        assert!(h.port.sys_time_reads.is_empty());
    }

    #[test]
    fn synchronize_converts_the_edge_with_the_current_cycle_ticks() {
        let mut h = harness(&[Some(EDGE)], &[Some(EDGE - 250_000), Some(EDGE - 240_000)]);
        h.port.clk_regs[usize::from(ADDR_CLK_CYCLE_TICKS)] = 20278;

        h.deliver(&Frame::new(Cmd::Synchronize));

        assert_eq!(h.status(), Error::None);
        let ticks = EDGE / CYCLE * 20278;
        for i in 0..4 {
            assert_eq!(h.ctl(ADDR_SYNC_TIME_0 + i), (ticks >> (16 * i)) as u16);
        }
    }

    #[test]
    fn synchronize_returns_sync_not_ready_before_the_pulse_runs() {
        let mut h = Harness::new();
        h.port.next_sync_edge = None;

        h.deliver(&Frame::new(Cmd::Synchronize));
        assert_eq!(h.status(), Error::SyncNotReady);
        assert_eq!(h.ctl(ADDR_SYNC_TIME_0), 0);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 0);
    }

    #[test]
    fn synchronize_succeeds_when_the_readback_is_just_before_the_edge() {
        let mut h = harness(&[Some(EDGE)], &[Some(EDGE - CYCLE + 1), Some(EDGE - 1)]);

        h.deliver(&Frame::new(Cmd::Synchronize));

        assert_eq!(h.status(), Error::None);
        assert_sync_time(&h, EDGE);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 1);
    }

    #[test]
    fn synchronize_waits_until_the_written_edge_is_the_next_one() {
        let mut h = harness(
            &[Some(EDGE)],
            &[
                Some(EDGE - CYCLE - 200_000),
                Some(EDGE - CYCLE - 1),
                Some(EDGE - CYCLE),
                Some(EDGE - CYCLE + 1),
                Some(EDGE - CYCLE + 10_000),
            ],
        );

        h.deliver(&Frame::new(Cmd::Synchronize));

        assert_eq!(h.status(), Error::None);
        assert_sync_time(&h, EDGE);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 1);
        assert!(h.port.sys_time_reads.is_empty());
    }

    #[test]
    fn synchronize_returns_sync_not_ready_when_the_clock_never_reaches_the_cycle_before() {
        let mut h = harness(&[Some(EDGE)], &[Some(EDGE - CYCLE)]);

        h.deliver(&Frame::new(Cmd::Synchronize));

        assert_eq!(h.status(), Error::SyncNotReady);
        assert_eq!(h.ctl(ADDR_SYNC_TIME_0), 0);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 0);
    }

    #[test]
    fn synchronize_returns_sync_not_ready_when_the_time_is_unavailable_before_the_latch() {
        let mut h = harness(&[Some(EDGE)], &[None]);

        h.deliver(&Frame::new(Cmd::Synchronize));

        assert_eq!(h.status(), Error::SyncNotReady);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 0);
    }

    #[test]
    fn synchronize_returns_sync_missed_when_the_readback_is_at_the_edge() {
        let mut h = harness(
            &[Some(EDGE), Some(EDGE + CYCLE)],
            &[Some(EDGE - 250_000), Some(EDGE)],
        );

        h.deliver(&Frame::new(Cmd::Synchronize));

        assert_eq!(h.status(), Error::SyncMissed);
        assert_sync_time(&h, EDGE);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 1);
        assert!(!h.ctl_flags().contains(CtlFlags::SYNC_SET));
        assert_eq!(h.port.next_sync_edges.len(), 1);
        assert!(h.port.sys_time_reads.is_empty());
    }

    #[test]
    fn synchronize_returns_sync_not_ready_when_the_readback_time_is_unavailable() {
        let mut h = harness(&[Some(EDGE)], &[Some(EDGE - 1), None]);

        h.deliver(&Frame::new(Cmd::Synchronize));

        assert_eq!(h.status(), Error::SyncNotReady);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 1);
    }

    #[test]
    fn set_and_wait_update_times_out_when_latch_stuck() {
        let mut h = Harness::new();
        h.port.latch_stuck = true;

        h.port.next_sync_edge = NonZeroU64::new(0x1122_3344_5566_7788);
        h.port.sys_time = Some(0x1122_3344_5566_7788 - 1);
        h.deliver(&Frame::new(Cmd::Synchronize));
        assert_eq!(h.status(), Error::FpgaTimeout);
        assert_eq!(h.latch_count(CtlFlags::SYNC_SET), 1);

        h.port.latch_stuck = false;
    }
}
