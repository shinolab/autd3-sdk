use std::fmt::Write as _;
use std::path::Path;

use anyhow::{Context, Result, bail};

use crate::util::run;

const BRAM_DATA_WIDTH: u32 = 16;

const FIXED_STATES: [&str; 8] = [
    "REQ_WR_VER_PATCH",
    "REQ_WR_VER_MINOR",
    "REQ_WR_VER_MAJOR",
    "REQ_WR_FUNCTION_BITS",
    "WR_FPGA_STATE_RD_CTL_FLAG",
    "REQ_RD_CTL_FLAG",
    "SET_DONE_0",
    "SET_DONE_1",
];
#[derive(Clone)]
struct Param {
    addr: String,
    width: u32,
    name: String,
    default: &'static str,
}

impl Param {
    fn new(addr: &str, width: u32, name: &str, default: &'static str) -> Self {
        Self {
            addr: addr.to_string(),
            width,
            name: name.to_string(),
            default,
        }
    }
}

struct Group {
    name: &'static str,
    params: Vec<Param>,
    reject: Option<&'static str>,
    transition_invalid: Option<&'static str>,
}

impl Group {
    fn target(&self) -> String {
        if self.reject.is_some() {
            format!("{}_stage", self.name.to_lowercase())
        } else {
            format!("{}_SETTINGS", self.name)
        }
    }
}

struct State {
    name: String,
    req: Option<Param>,
    param: Option<Param>,
}

#[allow(clippy::too_many_lines)]
pub(crate) fn gen_controller(fpga_dir: &Path, check: bool) -> Result<()> {
    let path = fpga_dir.join("rtl/sources_1/new/controller/controller.veryl");
    crate::fpga::require_veryl()?;
    let debug_default = "{params::GPIO_O_TYPE::NONE, 56'd0}";
    let groups = vec![
        Group {
            name: "MOD",
            reject: Some("mod_reject"),
            transition_invalid: Some("mod_transition_invalid"),
            params: vec![
                Param::new("MOD_REQ_RD_BANK", 1, "REQ_RD_BANK", "1'd0"),
                Param::new(
                    "MOD_TRANSITION_MODE",
                    8,
                    "TRANSITION_MODE",
                    "params::TRANSITION_MODE::SYNC_IDX",
                ),
                Param::new("MOD_TRANSITION_VALUE", 64, "TRANSITION_VALUE", "64'd0"),
                Param::new("MOD_CYCLE0", 16, "CYCLE[0]", "16'd1"),
                Param::new("MOD_CYCLE1", 16, "CYCLE[1]", "16'd1"),
                Param::new("MOD_FREQ_DIV0", 16, "FREQ_DIV[0]", "16'd10"),
                Param::new("MOD_FREQ_DIV1", 16, "FREQ_DIV[1]", "16'd10"),
                Param::new("MOD_REP0", 16, "REP[0]", "16'hFFFF"),
                Param::new("MOD_REP1", 16, "REP[1]", "16'hFFFF"),
            ],
        },
        Group {
            name: "PATTERN",
            reject: Some("pattern_reject"),
            transition_invalid: Some("pattern_transition_invalid"),
            params: vec![
                Param::new("PATTERN_REQ_RD_BANK", 1, "REQ_RD_BANK", "1'd0"),
                Param::new(
                    "PATTERN_TRANSITION_MODE",
                    8,
                    "TRANSITION_MODE",
                    "params::TRANSITION_MODE::SYNC_IDX",
                ),
                Param::new("PATTERN_TRANSITION_VALUE", 64, "TRANSITION_VALUE", "64'd0"),
                Param::new("PATTERN_MODE0", 1, "MODE[0]", "params::EMISSION_TYPE::RAW"),
                Param::new("PATTERN_MODE1", 1, "MODE[1]", "params::EMISSION_TYPE::RAW"),
                Param::new("PATTERN_CYCLE0", 16, "CYCLE[0]", "16'd0"),
                Param::new("PATTERN_CYCLE1", 16, "CYCLE[1]", "16'd0"),
                Param::new("PATTERN_FREQ_DIV0", 16, "FREQ_DIV[0]", "16'hFFFF"),
                Param::new("PATTERN_FREQ_DIV1", 16, "FREQ_DIV[1]", "16'hFFFF"),
                Param::new("PATTERN_SOUND_SPEED0", 16, "SOUND_SPEED[0]", "16'd0"),
                Param::new("PATTERN_SOUND_SPEED1", 16, "SOUND_SPEED[1]", "16'd0"),
                Param::new("PATTERN_REP0", 16, "REP[0]", "16'hFFFF"),
                Param::new("PATTERN_REP1", 16, "REP[1]", "16'hFFFF"),
                Param::new("PATTERN_NUM_FOCI0", 8, "NUM_FOCI[0]", "8'd1"),
                Param::new("PATTERN_NUM_FOCI1", 8, "NUM_FOCI[1]", "8'd1"),
            ],
        },
        Group {
            name: "SILENCER",
            reject: Some("silencer_reject"),
            transition_invalid: None,
            params: vec![
                Param::new("SILENCER_FLAG", 8, "FLAG", "8'd0"),
                Param::new(
                    "SILENCER_UPDATE_RATE_INTENSITY",
                    16,
                    "UPDATE_RATE_INTENSITY",
                    "16'd256",
                ),
                Param::new(
                    "SILENCER_UPDATE_RATE_PHASE",
                    16,
                    "UPDATE_RATE_PHASE",
                    "16'd256",
                ),
                Param::new(
                    "SILENCER_COMPLETION_STEPS_INTENSITY",
                    16,
                    "COMPLETION_STEPS_INTENSITY",
                    "16'd10",
                ),
                Param::new(
                    "SILENCER_COMPLETION_STEPS_PHASE",
                    16,
                    "COMPLETION_STEPS_PHASE",
                    "16'd40",
                ),
            ],
        },
        Group {
            name: "DEBUG",
            reject: None,
            transition_invalid: None,
            params: vec![
                Param::new("DEBUG_VALUE0", 64, "VALUE[0]", debug_default),
                Param::new("DEBUG_VALUE1", 64, "VALUE[1]", debug_default),
                Param::new("DEBUG_VALUE2", 64, "VALUE[2]", debug_default),
                Param::new("DEBUG_VALUE3", 64, "VALUE[3]", debug_default),
            ],
        },
        Group {
            name: "SYNC",
            reject: None,
            transition_invalid: None,
            params: vec![Param::new("SYNC_TIME", 64, "SYNC_TIME", "64'd0")],
        },
    ];
    let mut all_states: Vec<(&Group, Vec<State>)> = Vec::new();
    for group in &groups {
        let mut sub = Vec::new();
        for param in &group.params {
            if param.width <= BRAM_DATA_WIDTH {
                sub.push(param.clone());
            } else {
                let n = param.width / BRAM_DATA_WIDTH;
                for i in 0..n {
                    let hi = param.width.min(BRAM_DATA_WIDTH * (i + 1)) - 1;
                    let lo = BRAM_DATA_WIDTH * i;
                    sub.push(Param {
                        addr: format!("{}_{i}", param.addr),
                        width: BRAM_DATA_WIDTH.min(param.width - BRAM_DATA_WIDTH * i),
                        name: format!("{}[{hi}:{lo}]", param.name),
                        default: param.default,
                    });
                }
            }
        }
        let n = sub.len();
        let mut states = Vec::new();
        for k in 0..n + 3 {
            let req = sub.get(k).cloned();
            let param = k.checked_sub(3).map(|i| sub[i].clone());
            let name = req
                .iter()
                .map(|p| format!("REQ_{}", p.addr))
                .chain(param.iter().map(|p| format!("RD_{}", p.addr)))
                .collect::<Vec<_>>()
                .join("_");
            states.push(State { name, req, param });
        }
        let tails: &[&str] = if group.reject.is_some() {
            &["VALIDATE", "COMMIT", "CLR_UPDATE_SETTINGS_BIT"]
        } else {
            &["COMMIT", "CLR_UPDATE_SETTINGS_BIT"]
        };
        for tail in tails {
            states.push(State {
                name: format!("{}_{tail}", group.name),
                req: None,
                param: None,
            });
        }
        all_states.push((group, states));
    }
    let total: usize = all_states.iter().map(|(_, s)| s.len()).sum();
    let enum_width = (u32::try_from(FIXED_STATES.len() + total).unwrap() - 1).ilog2() + 1;
    let mut source = String::new();
    source.push_str(
        r"module controller (
    CLK                       : input   clock                        ,
    ENABLE                    : input   logic                        ,
    THERMO                    : input   logic                        ,
    PATTERN_BANK              : input   logic                        ,
    MOD_BANK                  : input   logic                        ,
    PATTERN_EXT_ACTIVE        : input   logic                        ,
    MOD_EXT_ACTIVE            : input   logic                        ,
    PATTERN_CYCLE             : input   logic<16>                    ,
    PATTERN_STOPPED           : input   logic                        ,
    MOD_STOPPED               : input   logic                        ,
    PATTERN_TRANSITION_PENDING: input   logic                        ,
    MOD_TRANSITION_PENDING    : input   logic                        ,
    SYNC_RESYNC_COUNT         : input   logic<8>                     ,
    cnt_bus                   : modport cnt_bus_if::out_port         ,
    #[allow(initial_assign)]
    MOD_SETTINGS: output settings::mod_settings_t,
    #[allow(initial_assign)]
    PATTERN_SETTINGS: output settings::pattern_settings_t,
    #[allow(initial_assign)]
    SILENCER_SETTINGS: output settings::silencer_settings_t,
    #[allow(initial_assign)]
    SYNC_SETTINGS: output settings::sync_settings_t,
    #[allow(initial_assign)]
    DEBUG_SETTINGS: output settings::debug_settings_t,
    FORCE_FAN: output logic,
    FAILSAFE: output logic,
    GPIO_IN: output logic [4],
) {
    var function_bits: logic<8>;
    always_comb {
        function_bits = 8'd0;
        function_bits[params::FuncDynamicFreqBit] = 1'b1;
        function_bits[params::FuncFlashOtaBit] = 1'b1;
        function_bits[params::FuncStrictSilencerGuardBit] = 1'b1;
        function_bits[params::FuncCpuWatchdogBit] = 1'b1;
        function_bits[params::FuncSyncPhaseLockBit] = 1'b1;
        function_bits[params::FuncEmulatorBit] = 1'b0;
    }

    #[allow(initial_assign)]
    var ctl_flags: logic<16>;
    #[allow(initial_assign)]
    var ctl_flags_cand: logic<16>;
    #[allow(initial_assign)]
    var set_result: logic<16>;

    #[allow(initial_assign)]
    var we: logic;
    var addr: logic<8>;
    var din: logic<16>;
    var dout: logic<16>;

    #[allow(initial_assign)]
    var fpga_state_prev: logic<16>;

    assign cnt_bus.WE = we;
    assign cnt_bus.ADDR = addr;
    assign cnt_bus.DIN = din;
    assign dout = cnt_bus.DOUT;

    assign FORCE_FAN = ctl_flags[params::CTL_FLAG_BIT::FORCE_FAN];
    assign FAILSAFE = ctl_flags[params::CTL_FLAG_BIT::FAILSAFE];
    assign GPIO_IN[0] = ctl_flags[params::CTL_FLAG_BIT::GPIO_IN_0];
    assign GPIO_IN[1] = ctl_flags[params::CTL_FLAG_BIT::GPIO_IN_1];
    assign GPIO_IN[2] = ctl_flags[params::CTL_FLAG_BIT::GPIO_IN_2];
    assign GPIO_IN[3] = ctl_flags[params::CTL_FLAG_BIT::GPIO_IN_3];

    var fpga_state_din: logic<16>;
    always_comb {
        fpga_state_din = 16'd0;
        fpga_state_din[params::FPGA_STATE_BIT::THERMAL_ASSERT] = THERMO;
        fpga_state_din[params::FPGA_STATE_BIT::MOD_BANK] = MOD_BANK;
        fpga_state_din[params::FPGA_STATE_BIT::PATTERN_BANK] = PATTERN_BANK;
        fpga_state_din[params::FPGA_STATE_BIT::PATTERN_MODE] = PATTERN_CYCLE == 16'd0;
        fpga_state_din[params::FPGA_STATE_BIT::PATTERN_STOPPED] = PATTERN_STOPPED;
        fpga_state_din[params::FPGA_STATE_BIT::MOD_STOPPED] = MOD_STOPPED;
        fpga_state_din[params::FPGA_STATE_BIT::PATTERN_TRANSITION_PENDING] = PATTERN_TRANSITION_PENDING;
        fpga_state_din[params::FPGA_STATE_BIT::MOD_TRANSITION_PENDING] = MOD_TRANSITION_PENDING;
        fpga_state_din[15:8] = SYNC_RESYNC_COUNT;
    }

    var mod_stage: settings::mod_settings_t;
    var pattern_stage: settings::pattern_settings_t;
    var silencer_stage: settings::silencer_settings_t;

    function is_strict (
        flag: input logic<8>,
    ) -> logic {
        return flag[params::SILENCER_FLAG_BIT::STRICT_MODE] & ~flag[params::SILENCER_FLAG_BIT::FIXED_UPDATE_RATE_MODE];
    }

",
    );
    for (name, extra) in [("mod", false), ("pattern", true)] {
        let upper = name.to_uppercase();
        let violates = |div: &str, steps: &str| {
            if extra {
                format!(
                    "(({div} <: {steps}.COMPLETION_STEPS_INTENSITY) | ({div} <: {steps}.COMPLETION_STEPS_PHASE))"
                )
            } else {
                format!("({div} <: {steps}.COMPLETION_STEPS_INTENSITY)")
            }
        };
        writeln!(
            &mut source,
            r"    var {name}_stage_finite: logic;
    var {name}_stage_waits: logic;
    var {name}_now_waits: logic;
    var {name}_stage_all: logic;
    var {name}_now_all: logic;
    var {name}_stage_ng: logic<params::NumBanks>;
    var {name}_now_ng: logic<params::NumBanks>;
    var {name}_transition_invalid: logic;
    var {name}_reject: logic;
    assign {name}_stage_finite = {name}_stage.REP[{name}_stage.REQ_RD_BANK] != params::RepInfinite;
    assign {name}_stage_waits = inside {name}_stage.TRANSITION_MODE {{params::TRANSITION_MODE::SYNC_IDX, params::TRANSITION_MODE::SYS_TIME, params::TRANSITION_MODE::GPIO}};
    assign {name}_now_waits = inside {upper}_SETTINGS.TRANSITION_MODE {{params::TRANSITION_MODE::SYNC_IDX, params::TRANSITION_MODE::SYS_TIME, params::TRANSITION_MODE::GPIO}};
    assign {name}_now_all = if {name}_now_waits ? {upper}_EXT_ACTIVE : ({upper}_SETTINGS.TRANSITION_MODE == params::TRANSITION_MODE::EXT);
    assign {name}_stage_all = if {name}_stage_waits ? {name}_now_all : ({name}_stage.TRANSITION_MODE == params::TRANSITION_MODE::EXT);
    for b in 0..params::NumBanks :gen_{name}_strict_guard {{
        var stage_used: logic;
        var now_used: logic;
        assign stage_used = {name}_stage_all | ({name}_stage.REQ_RD_BANK == b as 1) | ({name}_stage_waits & ({upper}_BANK == b as 1));
        assign now_used = {name}_now_all | ({upper}_SETTINGS.REQ_RD_BANK == b as 1) | ({name}_now_waits & ({upper}_BANK == b as 1));
        assign {name}_stage_ng[b] = stage_used & {};
        assign {name}_now_ng[b] = now_used & {};
    }}
    assign {name}_transition_invalid = !{name}_stage_waits & ({name}_stage_finite | !(inside {name}_stage.TRANSITION_MODE {{params::TRANSITION_MODE::IMMEDIATE, params::TRANSITION_MODE::EXT}}));
    assign {name}_reject = (is_strict(SILENCER_SETTINGS.FLAG) & (|{name}_stage_ng)) | {name}_transition_invalid;
",
            violates(&format!("{name}_stage.FREQ_DIV[b]"), "SILENCER_SETTINGS"),
            violates(&format!("{upper}_SETTINGS.FREQ_DIV[b]"), "silencer_stage"),
        )
        .unwrap();
    }
    source.push_str(
        r"    var silencer_reject: logic;
    assign silencer_reject = is_strict(silencer_stage.FLAG) & ((|mod_now_ng) | (|pattern_now_ng));

",
    );
    writeln!(source, "    enum state_t: logic<{enum_width}> {{").unwrap();
    for name in FIXED_STATES.iter().copied().chain(
        all_states
            .iter()
            .flat_map(|(_, states)| states.iter())
            .map(|s| s.name.as_str()),
    ) {
        writeln!(source, "        {name},").unwrap();
    }
    source.push_str(
        r"    }

    #[allow(initial_assign)]
    var state: state_t;

    always_ff (CLK) {
        if !ENABLE {
            state = state_t::REQ_WR_VER_PATCH;
            we = 1'b0;
            fpga_state_prev = 16'hFFFF;
            ctl_flags = 16'd0;
            ctl_flags_cand = 16'd0;
            set_result = 16'd0;
",
    );
    for (group, _) in &all_states {
        writeln!(
            &mut source,
            "            {}_SETTINGS.UPDATE = 1'b0;",
            group.name
        )
        .unwrap();
    }
    source.push_str(
        r"        } else {
            case state {
                state_t::REQ_WR_VER_PATCH: {
                    we = 1'b1;
                    din = {8'd0, params::VersionNumPatch};
                    addr = params::ADDR::VERSION_NUM_PATCH;
                    state = state_t::REQ_WR_VER_MINOR;
                }
                state_t::REQ_WR_VER_MINOR: {
                    din = {8'd0, params::VersionNumMinor};
                    addr = params::ADDR::VERSION_NUM_MINOR;
                    state = state_t::REQ_WR_VER_MAJOR;
                }
                state_t::REQ_WR_VER_MAJOR: {
                    din = {8'd0, params::VersionNumMajor};
                    addr = params::ADDR::VERSION_NUM_MAJOR;
                    state = state_t::REQ_WR_FUNCTION_BITS;
                }
                state_t::REQ_WR_FUNCTION_BITS: {
                    din = {8'd0, function_bits};
                    addr = params::ADDR::FUNCTION_BITS;
                    state = state_t::REQ_RD_CTL_FLAG;
                }
                state_t::WR_FPGA_STATE_RD_CTL_FLAG: {
                    addr = params::ADDR::FPGA_STATE;
                    if fpga_state_din != fpga_state_prev {
                        we = 1'b1;
                        din = fpga_state_din;
                        fpga_state_prev = fpga_state_din;
                    } else {
                        we = 1'b0;
                    }
",
    );
    let dispatch: Vec<String> = all_states
        .iter()
        .map(|(group, states)| {
            let name = group.name;
            format!(
                r"if ctl_flags[params::CTL_FLAG_BIT::{name}_SET] {{
                        ctl_flags[params::CTL_FLAG_BIT::{name}_SET] = 1'b0;
                        state = state_t::{};
                    }}",
                states[0].name
            )
        })
        .collect();
    writeln!(
        &mut source,
        r"                    {} else {{
                        ctl_flags_cand = dout;
                        if dout == ctl_flags_cand {{
                            ctl_flags = dout;
                            set_result[params::SetResultTransitionInvalidBit] = 1'b0;
                        }}
                        state = state_t::REQ_RD_CTL_FLAG;
                    }}
                }}
                state_t::REQ_RD_CTL_FLAG: {{
                    we = 1'b0;
                    addr = params::ADDR::CTL_FLAG;
                    state = state_t::WR_FPGA_STATE_RD_CTL_FLAG;
                }}
                state_t::SET_DONE_0: {{
                    we = 1'b0;
                    state = state_t::SET_DONE_1;
                }}
                state_t::SET_DONE_1: {{
                    addr = params::ADDR::FPGA_STATE;
                    state = state_t::REQ_RD_CTL_FLAG;
                }}",
        dispatch.join(" else ")
    )
    .unwrap();
    for (group, states) in &all_states {
        let name = group.name;
        let target = group.target();
        let len = states.len();
        for (i, state) in states.iter().enumerate() {
            write!(&mut source, "                state_t::{}: {{", state.name).unwrap();

            if i == 0 {
                source.push_str("\n                    we = 1'b0;");
            }

            if let Some(req) = &state.req {
                write!(
                    &mut source,
                    "\n                    addr = params::ADDR::{};",
                    req.addr
                )
                .unwrap();
            }

            if let Some(param) = &state.param {
                let width = param.width;
                let dout_range = if width == BRAM_DATA_WIDTH {
                    String::new()
                } else if width == 1 {
                    "[0]".to_string()
                } else {
                    format!("[{}:0]", width - 1)
                };
                write!(
                    &mut source,
                    "\n                    {target}.{} = dout{dout_range};",
                    param.name
                )
                .unwrap();
            }

            if i == len - 3
                && let Some(reject) = group.reject
            {
                write!(
                    &mut source,
                    "\n                    set_result[params::CTL_FLAG_BIT::{name}_SET] = {reject};"
                )
                .unwrap();
                if let Some(invalid) = group.transition_invalid {
                    write!(
                        &mut source,
                        "\n                    set_result[params::SetResultTransitionInvalidBit] = set_result[params::SetResultTransitionInvalidBit] | {invalid};"
                    )
                    .unwrap();
                }
            }

            if i == len - 2 {
                if group.reject.is_some() {
                    write!(
                        &mut source,
                        "\n                    if !set_result[params::CTL_FLAG_BIT::{name}_SET] {{"
                    )
                    .unwrap();
                    for param in &group.params {
                        write!(
                            &mut source,
                            "\n                        {name}_SETTINGS.{0} = {target}.{0};",
                            param.name
                        )
                        .unwrap();
                    }
                    write!(
                        &mut source,
                        r"
                        {name}_SETTINGS.UPDATE = 1'b1;
                    }}
                    we = 1'b1;
                    addr = params::ADDR::SILENCER_SET_RESULT;
                    din = set_result;"
                    )
                    .unwrap();
                } else {
                    write!(
                        &mut source,
                        "\n                    {name}_SETTINGS.UPDATE = 1'b1;"
                    )
                    .unwrap();
                }
            }

            if i + 1 < len {
                write!(
                    &mut source,
                    "\n                    state = state_t::{};",
                    states[i + 1].name
                )
                .unwrap();
            }

            if i == len - 1 {
                write!(
                    &mut source,
                    r"
                    {name}_SETTINGS.UPDATE = 1'b0;
                    we = 1'b1;
                    addr = params::ADDR::CTL_FLAG;
                    din = ctl_flags;
                    ctl_flags_cand = ctl_flags;
                    state = state_t::SET_DONE_0;"
                )
                .unwrap();
            }

            source.push_str("\n                }\n");
        }
    }
    source.push_str(
        r"                default: {
                    state = state_t::WR_FPGA_STATE_RD_CTL_FLAG;
                }
            }
        }
    }

    initial {
        state = state_t::REQ_WR_VER_PATCH;
        we = 1'b0;
        fpga_state_prev = 16'hFFFF;
        ctl_flags = 16'd0;
        ctl_flags_cand = 16'd0;
        set_result = 16'd0;",
    );
    for group in &groups {
        write!(
            &mut source,
            "\n        {}_SETTINGS.UPDATE = 1'b0;",
            group.name
        )
        .unwrap();
        for param in &group.params {
            write!(
                &mut source,
                "\n        {}_SETTINGS.{} = {};",
                group.name, param.name, param.default
            )
            .unwrap();
        }
    }
    source.push_str("\n    }\n}\n");
    let committed = std::fs::read_to_string(&path)
        .with_context(|| format!("failed to read {}", path.display()))?;
    let tests = committed.find("\n#[test(").map_or("", |i| &committed[i..]);
    let contents = veryl_fmt(fpga_dir, &source)? + tests;

    if check {
        if committed != contents {
            let line = committed
                .lines()
                .zip(contents.lines())
                .position(|(a, b)| a != b)
                .map_or_else(
                    || committed.lines().count().min(contents.lines().count()) + 1,
                    |i| i + 1,
                );
            bail!(
                "{} differs from the generator output (first difference at line {line}); \
                 edit xtask/src/fpga_codegen.rs and run `cargo xtask fpga gen-controller`",
                path.display()
            );
        }
        println!("{} is up to date", path.display());
        return Ok(());
    }

    std::fs::write(&path, contents)
        .with_context(|| format!("failed to write {}", path.display()))?;
    println!("generated {}", path.display());
    Ok(())
}

fn veryl_fmt(fpga_dir: &Path, source: &str) -> Result<String> {
    let dir = std::env::temp_dir().join(format!("autd3-gen-controller-{}", std::process::id()));
    std::fs::create_dir_all(&dir).with_context(|| format!("failed to create {}", dir.display()))?;
    let formatted = (|| {
        std::fs::copy(fpga_dir.join("Veryl.toml"), dir.join("Veryl.toml"))
            .context("failed to copy Veryl.toml")?;
        let file = dir.join("controller.veryl");
        std::fs::write(&file, source)
            .with_context(|| format!("failed to write {}", file.display()))?;
        run("veryl", ["fmt", "--quiet"], &dir)
            .context("veryl fmt failed on the generated controller")?;
        std::fs::read_to_string(&file).with_context(|| format!("failed to read {}", file.display()))
    })();
    std::fs::remove_dir_all(&dir).with_context(|| format!("failed to remove {}", dir.display()))?;
    formatted
}
