use autd3_cpu_wire::value::MmcmConfig;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct DrpWrite {
    pub(crate) addr: u16,
    pub(crate) keep: u16,
    pub(crate) data: u16,
}

#[allow(clippy::unusual_byte_groupings)]
const LOCK: [u64; 64] = [
    0b00110_00110_1111101000_1111101001_0000000001,
    0b00110_00110_1111101000_1111101001_0000000001,
    0b01000_01000_1111101000_1111101001_0000000001,
    0b01011_01011_1111101000_1111101001_0000000001,
    0b01110_01110_1111101000_1111101001_0000000001,
    0b10001_10001_1111101000_1111101001_0000000001,
    0b10011_10011_1111101000_1111101001_0000000001,
    0b10110_10110_1111101000_1111101001_0000000001,
    0b11001_11001_1111101000_1111101001_0000000001,
    0b11100_11100_1111101000_1111101001_0000000001,
    0b11111_11111_1110000100_1111101001_0000000001,
    0b11111_11111_1100111001_1111101001_0000000001,
    0b11111_11111_1011101110_1111101001_0000000001,
    0b11111_11111_1010111100_1111101001_0000000001,
    0b11111_11111_1010001010_1111101001_0000000001,
    0b11111_11111_1001110001_1111101001_0000000001,
    0b11111_11111_1000111111_1111101001_0000000001,
    0b11111_11111_1000100110_1111101001_0000000001,
    0b11111_11111_1000001101_1111101001_0000000001,
    0b11111_11111_0111110100_1111101001_0000000001,
    0b11111_11111_0111011011_1111101001_0000000001,
    0b11111_11111_0111000010_1111101001_0000000001,
    0b11111_11111_0110101001_1111101001_0000000001,
    0b11111_11111_0110010000_1111101001_0000000001,
    0b11111_11111_0110010000_1111101001_0000000001,
    0b11111_11111_0101110111_1111101001_0000000001,
    0b11111_11111_0101011110_1111101001_0000000001,
    0b11111_11111_0101011110_1111101001_0000000001,
    0b11111_11111_0101000101_1111101001_0000000001,
    0b11111_11111_0101000101_1111101001_0000000001,
    0b11111_11111_0100101100_1111101001_0000000001,
    0b11111_11111_0100101100_1111101001_0000000001,
    0b11111_11111_0100101100_1111101001_0000000001,
    0b11111_11111_0100010011_1111101001_0000000001,
    0b11111_11111_0100010011_1111101001_0000000001,
    0b11111_11111_0100010011_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
    0b11111_11111_0011111010_1111101001_0000000001,
];

#[allow(clippy::unusual_byte_groupings)]
const FILTER_OPTIMIZED: [u16; 64] = [
    0b0010_1111_00,
    0b0100_1111_00,
    0b0101_1011_00,
    0b0111_0111_00,
    0b1101_0111_00,
    0b1110_1011_00,
    0b1110_1101_00,
    0b1111_0011_00,
    0b1110_0101_00,
    0b1111_0101_00,
    0b1111_1001_00,
    0b1101_0001_00,
    0b1111_1001_00,
    0b1111_1001_00,
    0b1111_1001_00,
    0b1111_1001_00,
    0b1111_0101_00,
    0b1111_0101_00,
    0b1100_0001_00,
    0b1100_0001_00,
    0b1100_0001_00,
    0b0101_1100_00,
    0b0101_1100_00,
    0b0101_1100_00,
    0b0101_1100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0011_0100_00,
    0b0010_1000_00,
    0b0010_1000_00,
    0b0010_1000_00,
    0b0010_1000_00,
    0b0010_1000_00,
    0b0111_0001_00,
    0b0111_0001_00,
    0b0100_1100_00,
    0b0100_1100_00,
    0b0100_1100_00,
    0b0100_1100_00,
    0b0110_0001_00,
    0b0110_0001_00,
    0b0101_0110_00,
    0b0101_0110_00,
    0b0101_0110_00,
    0b0010_0100_00,
    0b0010_0100_00,
    0b0010_0100_00,
    0b0010_0100_00,
    0b0100_1010_00,
    0b0011_1100_00,
    0b0011_1100_00,
];

fn counter(divide: u8) -> (u16, u16) {
    if divide == 1 {
        return ((1 << 6) | 1, 1 << 6);
    }
    let high = divide / 2;
    let low = divide - high;
    (
        (u16::from(high & 0x3F) << 6) | u16::from(low & 0x3F),
        u16::from(divide % 2) << 7,
    )
}

fn clkfbout(mult: u8, frac: u16) -> (u16, u16, u16) {
    let (high_low, edge_no_count) = counter(mult);
    if frac == 0 {
        return (0, high_low, edge_no_count);
    }
    let eighths = (frac / 125) as u8;
    let half = mult / 2;
    let odd = mult - 2 * half;
    let odd_and_frac = 8 * odd + eighths;
    let low = half.wrapping_sub(u8::from(odd_and_frac <= 9));
    let high = half.wrapping_sub(u8::from(odd_and_frac <= 8));
    let pm_fall = ((odd << 2) + (eighths >> 1)) & 7;
    let wf_fall = (2..=9).contains(&odd_and_frac) || (eighths == 1 && mult == 2);
    let wf_rise = (1..=8).contains(&odd_and_frac);
    (
        (u16::from(pm_fall) << 11) | (u16::from(wf_fall) << 10),
        (u16::from(high & 0x3F) << 6) | u16::from(low & 0x3F),
        (u16::from(eighths) << 12) | (1 << 11) | (u16::from(wf_rise) << 10) | edge_no_count,
    )
}

fn bits(value: u64, high: u32, low: u32) -> u16 {
    ((value >> low) & ((1 << (high - low + 1)) - 1)) as u16
}

pub(crate) fn drp_writes(config: MmcmConfig) -> [DrpWrite; 11] {
    let (out0_high_low, out0_edge_no_count) = counter(config.clkout0_divide);
    let (divclk_high_low, divclk_edge_no_count) = counter(config.divclk_divide);
    let (fb_frac_bits, fb_reg1, fb_reg2) = clkfbout(config.clkfbout_mult, config.clkfbout_frac);
    let lock = LOCK[usize::from(config.clkfbout_mult) - 1];
    let filter = u64::from(FILTER_OPTIMIZED[usize::from(config.clkfbout_mult) - 1]);
    [
        DrpWrite {
            addr: 0x08,
            keep: 0xF000,
            data: out0_high_low,
        },
        DrpWrite {
            addr: 0x09,
            keep: 0xFF3F,
            data: out0_edge_no_count,
        },
        DrpWrite {
            addr: 0x13,
            keep: 0xC3FF,
            data: fb_frac_bits,
        },
        DrpWrite {
            addr: 0x14,
            keep: 0x1000,
            data: fb_reg1,
        },
        DrpWrite {
            addr: 0x15,
            keep: 0x8000,
            data: fb_reg2,
        },
        DrpWrite {
            addr: 0x16,
            keep: 0xC000,
            data: (divclk_edge_no_count << 6) | divclk_high_low,
        },
        DrpWrite {
            addr: 0x18,
            keep: 0xFC00,
            data: bits(lock, 29, 20),
        },
        DrpWrite {
            addr: 0x19,
            keep: 0x8000,
            data: (bits(lock, 34, 30) << 10) | bits(lock, 9, 0),
        },
        DrpWrite {
            addr: 0x1A,
            keep: 0x8000,
            data: (bits(lock, 39, 35) << 10) | bits(lock, 19, 10),
        },
        DrpWrite {
            addr: 0x4E,
            keep: 0x66FF,
            data: (bits(filter, 9, 9) << 15)
                | (bits(filter, 8, 7) << 11)
                | (bits(filter, 6, 6) << 8),
        },
        DrpWrite {
            addr: 0x4F,
            keep: 0x666F,
            data: (bits(filter, 5, 5) << 15)
                | (bits(filter, 4, 3) << 11)
                | (bits(filter, 2, 1) << 7)
                | (bits(filter, 0, 0) << 4),
        },
    ]
}

#[cfg(test)]
mod tests {
    use autd3_cpu_wire::value::UltrasoundFreq;

    use super::*;

    fn achievable() -> impl Iterator<Item = MmcmConfig> {
        (19968..=20992).filter_map(|k| UltrasoundFreq::from_ticks_per_ms(k)?.mmcm())
    }

    #[test]
    fn the_writes_match_what_the_clk_wiz_drp_engine_computes_for_the_written_fields() {
        for (ticks_per_ms, expected) in [
            (
                19968,
                [
                    (0x08, 0xF000, 0x0659),
                    (0x09, 0xFF3F, 0x0000),
                    (0x13, 0xC3FF, 0x0000),
                    (0x14, 0x1000, 0x04D4),
                    (0x15, 0x8000, 0x0080),
                    (0x16, 0xC000, 0x1041),
                    (0x18, 0xFC00, 0x00FA),
                    (0x19, 0x8000, 0x7C01),
                    (0x1A, 0x8000, 0x7FE9),
                    (0x4E, 0x66FF, 0x0900),
                    (0x4F, 0x666F, 0x1000),
                ],
            ),
            (
                20373,
                [
                    (0x08, 0xF000, 0x03CF),
                    (0x09, 0xFF3F, 0x0000),
                    (0x13, 0xC3FF, 0x3800),
                    (0x14, 0x1000, 0x02CB),
                    (0x15, 0x8000, 0x7880),
                    (0x16, 0xC000, 0x1041),
                    (0x18, 0xFC00, 0x01A9),
                    (0x19, 0x8000, 0x7C01),
                    (0x1A, 0x8000, 0x7FE9),
                    (0x4E, 0x66FF, 0x1100),
                    (0x4F, 0x666F, 0x9000),
                ],
            ),
            (
                19974,
                [
                    (0x08, 0xF000, 0x03D0),
                    (0x09, 0xFF3F, 0x0080),
                    (0x13, 0xC3FF, 0x0C00),
                    (0x14, 0x1000, 0x05D7),
                    (0x15, 0x8000, 0x3C00),
                    (0x16, 0xC000, 0x0041),
                    (0x18, 0xFC00, 0x00FA),
                    (0x19, 0x8000, 0x7C01),
                    (0x1A, 0x8000, 0x7FE9),
                    (0x4E, 0x66FF, 0x1900),
                    (0x4F, 0x666F, 0x0100),
                ],
            ),
            (
                19972,
                [
                    (0x08, 0xF000, 0x075D),
                    (0x09, 0xFF3F, 0x0000),
                    (0x13, 0xC3FF, 0x2800),
                    (0x14, 0x1000, 0x0596),
                    (0x15, 0x8000, 0x2880),
                    (0x16, 0xC000, 0x1041),
                    (0x18, 0xFC00, 0x00FA),
                    (0x19, 0x8000, 0x7C01),
                    (0x1A, 0x8000, 0x7FE9),
                    (0x4E, 0x66FF, 0x0800),
                    (0x4F, 0x666F, 0x8000),
                ],
            ),
        ] {
            let config = UltrasoundFreq::from_ticks_per_ms(ticks_per_ms)
                .and_then(UltrasoundFreq::mmcm)
                .unwrap();
            assert_eq!(
                drp_writes(config).map(|w| (w.addr, w.keep, w.data)),
                expected,
                "{ticks_per_ms}"
            );
        }
    }

    #[test]
    fn the_default_frequency_leaves_the_bitstream_registers_as_they_are() {
        let bitstream = [
            (0x08, 0x1659),
            (0x09, 0x0100),
            (0x13, 0x0040),
            (0x14, 0x1514),
            (0x15, 0x0000),
            (0x16, 0x1041),
            (0x18, 0x00FA),
            (0x19, 0x7C01),
            (0x1A, 0xFFE9),
            (0x4E, 0x0908),
            (0x4F, 0x1000),
        ];
        let writes = drp_writes(UltrasoundFreq::DEFAULT.mmcm().unwrap());
        for (w, (addr, value)) in writes.iter().zip(bitstream) {
            assert_eq!(w.addr, addr);
            assert_eq!((value & w.keep) | w.data, value, "{addr:#04X}");
        }
    }

    #[test]
    fn every_write_keeps_the_clkout0_phase_mux_and_stays_inside_its_fields() {
        for config in achievable() {
            let writes = drp_writes(config);
            assert_eq!(writes[1].addr, 0x09);
            assert_eq!(writes[1].keep & 0x0300, 0x0300);
            for w in writes {
                assert_eq!(w.data & w.keep, 0, "{config:?} {:#04X}", w.addr);
                assert_ne!(w.addr, 0x28);
            }
        }
    }
}
