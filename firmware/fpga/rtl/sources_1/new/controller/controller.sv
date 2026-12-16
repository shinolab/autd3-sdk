module controller (
    input var logic CLK,
    input var logic ENABLE,
    input var logic THERMO,
    input var logic PATTERN_BANK,
    input var logic MOD_BANK,
    input var logic PATTERN_EXT_ACTIVE,
    input var logic MOD_EXT_ACTIVE,
    input var logic [16-1:0] PATTERN_CYCLE,
    input var logic PATTERN_STOPPED,
    input var logic MOD_STOPPED,
    input var logic PATTERN_TRANSITION_PENDING,
    input var logic MOD_TRANSITION_PENDING,
    input var logic [8-1:0] SYNC_RESYNC_COUNT,
    cnt_bus_if.out_port cnt_bus,

    output var settings::mod_settings_t MOD_SETTINGS,

    output var settings::pattern_settings_t PATTERN_SETTINGS,

    output var settings::silencer_settings_t SILENCER_SETTINGS,

    output var settings::sync_settings_t SYNC_SETTINGS,

    output var settings::debug_settings_t DEBUG_SETTINGS,
    output var logic FORCE_FAN,
    output var logic FAILSAFE,
    output var logic GPIO_IN [4]
);
    logic [8-1:0] function_bits;
    always_comb begin
        function_bits = 8'd0;
        function_bits[params::FuncDynamicFreqBit] = 1'b0;
        function_bits[params::FuncFlashOtaBit] = 1'b1;
        function_bits[params::FuncStrictSilencerGuardBit] = 1'b1;
        function_bits[params::FuncCpuWatchdogBit] = 1'b1;
        function_bits[params::FuncSyncPhaseLockBit] = 1'b1;
        function_bits[params::FuncEmulatorBit] = 1'b0;
    end

    logic [16-1:0] ctl_flags;

    logic [16-1:0] ctl_flags_cand;

    logic [16-1:0] set_result;

    logic we;
    logic [8-1:0] addr;
    logic [16-1:0] din;
    logic [16-1:0] dout;

    logic [16-1:0] fpga_state_prev;

    always_comb cnt_bus.WE = we;
    always_comb cnt_bus.ADDR = addr;
    always_comb cnt_bus.DIN = din;
    always_comb dout = cnt_bus.DOUT;

    always_comb FORCE_FAN = ctl_flags[params::CTL_FLAG_BIT_FORCE_FAN];
    always_comb FAILSAFE = ctl_flags[params::CTL_FLAG_BIT_FAILSAFE];
    always_comb GPIO_IN[0] = ctl_flags[params::CTL_FLAG_BIT_GPIO_IN_0];
    always_comb GPIO_IN[1] = ctl_flags[params::CTL_FLAG_BIT_GPIO_IN_1];
    always_comb GPIO_IN[2] = ctl_flags[params::CTL_FLAG_BIT_GPIO_IN_2];
    always_comb GPIO_IN[3] = ctl_flags[params::CTL_FLAG_BIT_GPIO_IN_3];

    logic [16-1:0] fpga_state_din;
    always_comb begin
        fpga_state_din = 16'd0;
        fpga_state_din[params::FPGA_STATE_BIT_THERMAL_ASSERT] = THERMO;
        fpga_state_din[params::FPGA_STATE_BIT_MOD_BANK] = MOD_BANK;
        fpga_state_din[params::FPGA_STATE_BIT_PATTERN_BANK] = PATTERN_BANK;
        fpga_state_din[params::FPGA_STATE_BIT_PATTERN_MODE] = PATTERN_CYCLE == 16'd0;
        fpga_state_din[params::FPGA_STATE_BIT_PATTERN_STOPPED] = PATTERN_STOPPED;
        fpga_state_din[params::FPGA_STATE_BIT_MOD_STOPPED] = MOD_STOPPED;
        fpga_state_din[params::FPGA_STATE_BIT_PATTERN_TRANSITION_PENDING] = PATTERN_TRANSITION_PENDING;
        fpga_state_din[params::FPGA_STATE_BIT_MOD_TRANSITION_PENDING] = MOD_TRANSITION_PENDING;
        fpga_state_din[15:8] = SYNC_RESYNC_COUNT;
    end

    settings::mod_settings_t mod_stage;
    settings::pattern_settings_t pattern_stage;
    settings::silencer_settings_t silencer_stage;

    function automatic logic is_strict(
        input var logic [8-1:0] flag
    ) ;
        return flag[params::SILENCER_FLAG_BIT_STRICT_MODE] & ~flag[params::SILENCER_FLAG_BIT_FIXED_UPDATE_RATE_MODE];
    endfunction

    logic mod_stage_finite;
    logic mod_stage_waits;
    logic mod_now_waits;
    logic mod_stage_all;
    logic mod_now_all;
    logic [params::NumBanks-1:0] mod_stage_ng;
    logic [params::NumBanks-1:0] mod_now_ng;
    logic mod_transition_invalid;
    logic mod_reject;
    always_comb mod_stage_finite = mod_stage.REP[mod_stage.REQ_RD_BANK] != params::RepInfinite;
    always_comb mod_stage_waits = ((mod_stage.TRANSITION_MODE) inside {
        params::TRANSITION_MODE_SYNC_IDX, params::TRANSITION_MODE_SYS_TIME, params::TRANSITION_MODE_GPIO
    });
    always_comb mod_now_waits = ((MOD_SETTINGS.TRANSITION_MODE) inside {
        params::TRANSITION_MODE_SYNC_IDX, params::TRANSITION_MODE_SYS_TIME, params::TRANSITION_MODE_GPIO
    });
    always_comb mod_now_all = ((mod_now_waits) ? (
        MOD_EXT_ACTIVE
    ) : (
        (MOD_SETTINGS.TRANSITION_MODE == params::TRANSITION_MODE_EXT)
    ));
    always_comb mod_stage_all = ((mod_stage_waits) ? (
        mod_now_all
    ) : (
        (mod_stage.TRANSITION_MODE == params::TRANSITION_MODE_EXT)
    ));
    for (genvar b = 0; b < params::NumBanks; b++) begin :gen_mod_strict_guard
        logic stage_used;
        logic now_used;
        always_comb stage_used = mod_stage_all | (mod_stage.REQ_RD_BANK == 1'(b))
            | (mod_stage_waits & (MOD_BANK == 1'(b)));
        always_comb now_used = mod_now_all | (MOD_SETTINGS.REQ_RD_BANK == 1'(b))
            | (mod_now_waits & (MOD_BANK == 1'(b)));
        always_comb mod_stage_ng[b] = stage_used
            & (mod_stage.FREQ_DIV[b] < SILENCER_SETTINGS.COMPLETION_STEPS_INTENSITY);
        always_comb mod_now_ng[b] = now_used & (MOD_SETTINGS.FREQ_DIV[b] < silencer_stage.COMPLETION_STEPS_INTENSITY);
    end
    always_comb mod_transition_invalid = !mod_stage_waits
        & (mod_stage_finite
            | !(((mod_stage.TRANSITION_MODE) inside {params::TRANSITION_MODE_IMMEDIATE, params::TRANSITION_MODE_EXT})));
    always_comb mod_reject = (is_strict(SILENCER_SETTINGS.FLAG) & (|mod_stage_ng)) | mod_transition_invalid;

    logic pattern_stage_finite;
    logic pattern_stage_waits;
    logic pattern_now_waits;
    logic pattern_stage_all;
    logic pattern_now_all;
    logic [params::NumBanks-1:0] pattern_stage_ng;
    logic [params::NumBanks-1:0] pattern_now_ng;
    logic pattern_transition_invalid;
    logic pattern_reject;
    always_comb pattern_stage_finite = pattern_stage.REP[pattern_stage.REQ_RD_BANK] != params::RepInfinite;
    always_comb pattern_stage_waits = ((pattern_stage.TRANSITION_MODE) inside {
        params::TRANSITION_MODE_SYNC_IDX, params::TRANSITION_MODE_SYS_TIME, params::TRANSITION_MODE_GPIO
    });
    always_comb pattern_now_waits = ((PATTERN_SETTINGS.TRANSITION_MODE) inside {
        params::TRANSITION_MODE_SYNC_IDX, params::TRANSITION_MODE_SYS_TIME, params::TRANSITION_MODE_GPIO
    });
    always_comb pattern_now_all = ((pattern_now_waits) ? (
        PATTERN_EXT_ACTIVE
    ) : (
        (PATTERN_SETTINGS.TRANSITION_MODE == params::TRANSITION_MODE_EXT)
    ));
    always_comb pattern_stage_all = ((pattern_stage_waits) ? (
        pattern_now_all
    ) : (
        (pattern_stage.TRANSITION_MODE == params::TRANSITION_MODE_EXT)
    ));
    for (genvar b = 0; b < params::NumBanks; b++) begin :gen_pattern_strict_guard
        logic stage_used;
        logic now_used;
        always_comb stage_used = pattern_stage_all | (pattern_stage.REQ_RD_BANK == 1'(b))
            | (pattern_stage_waits & (PATTERN_BANK == 1'(b)));
        always_comb now_used = pattern_now_all | (PATTERN_SETTINGS.REQ_RD_BANK == 1'(b))
            | (pattern_now_waits & (PATTERN_BANK == 1'(b)));
        always_comb pattern_stage_ng[b] = stage_used
            & ((pattern_stage.FREQ_DIV[b] < SILENCER_SETTINGS.COMPLETION_STEPS_INTENSITY)
                | (pattern_stage.FREQ_DIV[b] < SILENCER_SETTINGS.COMPLETION_STEPS_PHASE));
        always_comb pattern_now_ng[b] = now_used
            & ((PATTERN_SETTINGS.FREQ_DIV[b] < silencer_stage.COMPLETION_STEPS_INTENSITY)
                | (PATTERN_SETTINGS.FREQ_DIV[b] < silencer_stage.COMPLETION_STEPS_PHASE));
    end
    always_comb pattern_transition_invalid = !pattern_stage_waits
        & (pattern_stage_finite
            | !(((pattern_stage.TRANSITION_MODE) inside {
                params::TRANSITION_MODE_IMMEDIATE, params::TRANSITION_MODE_EXT
            })));
    always_comb pattern_reject = (is_strict(SILENCER_SETTINGS.FLAG) & (|pattern_stage_ng)) | pattern_transition_invalid;

    logic silencer_reject;
    always_comb silencer_reject = is_strict(silencer_stage.FLAG) & ((|mod_now_ng) | (|pattern_now_ng));

    typedef enum logic [7-1:0] {
        state_t_REQ_WR_VER_PATCH,
        state_t_REQ_WR_VER_MINOR,
        state_t_REQ_WR_VER_MAJOR,
        state_t_REQ_WR_FUNCTION_BITS,
        state_t_WR_FPGA_STATE_RD_CTL_FLAG,
        state_t_REQ_RD_CTL_FLAG,
        state_t_SET_DONE_0,
        state_t_SET_DONE_1,
        state_t_REQ_MOD_REQ_RD_BANK,
        state_t_REQ_MOD_TRANSITION_MODE,
        state_t_REQ_MOD_TRANSITION_VALUE_0,
        state_t_REQ_MOD_TRANSITION_VALUE_1_RD_MOD_REQ_RD_BANK,
        state_t_REQ_MOD_TRANSITION_VALUE_2_RD_MOD_TRANSITION_MODE,
        state_t_REQ_MOD_TRANSITION_VALUE_3_RD_MOD_TRANSITION_VALUE_0,
        state_t_REQ_MOD_CYCLE0_RD_MOD_TRANSITION_VALUE_1,
        state_t_REQ_MOD_CYCLE1_RD_MOD_TRANSITION_VALUE_2,
        state_t_REQ_MOD_FREQ_DIV0_RD_MOD_TRANSITION_VALUE_3,
        state_t_REQ_MOD_FREQ_DIV1_RD_MOD_CYCLE0,
        state_t_REQ_MOD_REP0_RD_MOD_CYCLE1,
        state_t_REQ_MOD_REP1_RD_MOD_FREQ_DIV0,
        state_t_RD_MOD_FREQ_DIV1,
        state_t_RD_MOD_REP0,
        state_t_RD_MOD_REP1,
        state_t_MOD_VALIDATE,
        state_t_MOD_COMMIT,
        state_t_MOD_CLR_UPDATE_SETTINGS_BIT,
        state_t_REQ_PATTERN_REQ_RD_BANK,
        state_t_REQ_PATTERN_TRANSITION_MODE,
        state_t_REQ_PATTERN_TRANSITION_VALUE_0,
        state_t_REQ_PATTERN_TRANSITION_VALUE_1_RD_PATTERN_REQ_RD_BANK,
        state_t_REQ_PATTERN_TRANSITION_VALUE_2_RD_PATTERN_TRANSITION_MODE,
        state_t_REQ_PATTERN_TRANSITION_VALUE_3_RD_PATTERN_TRANSITION_VALUE_0,
        state_t_REQ_PATTERN_MODE0_RD_PATTERN_TRANSITION_VALUE_1,
        state_t_REQ_PATTERN_MODE1_RD_PATTERN_TRANSITION_VALUE_2,
        state_t_REQ_PATTERN_CYCLE0_RD_PATTERN_TRANSITION_VALUE_3,
        state_t_REQ_PATTERN_CYCLE1_RD_PATTERN_MODE0,
        state_t_REQ_PATTERN_FREQ_DIV0_RD_PATTERN_MODE1,
        state_t_REQ_PATTERN_FREQ_DIV1_RD_PATTERN_CYCLE0,
        state_t_REQ_PATTERN_SOUND_SPEED0_RD_PATTERN_CYCLE1,
        state_t_REQ_PATTERN_SOUND_SPEED1_RD_PATTERN_FREQ_DIV0,
        state_t_REQ_PATTERN_REP0_RD_PATTERN_FREQ_DIV1,
        state_t_REQ_PATTERN_REP1_RD_PATTERN_SOUND_SPEED0,
        state_t_REQ_PATTERN_NUM_FOCI0_RD_PATTERN_SOUND_SPEED1,
        state_t_REQ_PATTERN_NUM_FOCI1_RD_PATTERN_REP0,
        state_t_RD_PATTERN_REP1,
        state_t_RD_PATTERN_NUM_FOCI0,
        state_t_RD_PATTERN_NUM_FOCI1,
        state_t_PATTERN_VALIDATE,
        state_t_PATTERN_COMMIT,
        state_t_PATTERN_CLR_UPDATE_SETTINGS_BIT,
        state_t_REQ_SILENCER_FLAG,
        state_t_REQ_SILENCER_UPDATE_RATE_INTENSITY,
        state_t_REQ_SILENCER_UPDATE_RATE_PHASE,
        state_t_REQ_SILENCER_COMPLETION_STEPS_INTENSITY_RD_SILENCER_FLAG,
        state_t_REQ_SILENCER_COMPLETION_STEPS_PHASE_RD_SILENCER_UPDATE_RATE_INTENSITY,
        state_t_RD_SILENCER_UPDATE_RATE_PHASE,
        state_t_RD_SILENCER_COMPLETION_STEPS_INTENSITY,
        state_t_RD_SILENCER_COMPLETION_STEPS_PHASE,
        state_t_SILENCER_VALIDATE,
        state_t_SILENCER_COMMIT,
        state_t_SILENCER_CLR_UPDATE_SETTINGS_BIT,
        state_t_REQ_DEBUG_VALUE0_0,
        state_t_REQ_DEBUG_VALUE0_1,
        state_t_REQ_DEBUG_VALUE0_2,
        state_t_REQ_DEBUG_VALUE0_3_RD_DEBUG_VALUE0_0,
        state_t_REQ_DEBUG_VALUE1_0_RD_DEBUG_VALUE0_1,
        state_t_REQ_DEBUG_VALUE1_1_RD_DEBUG_VALUE0_2,
        state_t_REQ_DEBUG_VALUE1_2_RD_DEBUG_VALUE0_3,
        state_t_REQ_DEBUG_VALUE1_3_RD_DEBUG_VALUE1_0,
        state_t_REQ_DEBUG_VALUE2_0_RD_DEBUG_VALUE1_1,
        state_t_REQ_DEBUG_VALUE2_1_RD_DEBUG_VALUE1_2,
        state_t_REQ_DEBUG_VALUE2_2_RD_DEBUG_VALUE1_3,
        state_t_REQ_DEBUG_VALUE2_3_RD_DEBUG_VALUE2_0,
        state_t_REQ_DEBUG_VALUE3_0_RD_DEBUG_VALUE2_1,
        state_t_REQ_DEBUG_VALUE3_1_RD_DEBUG_VALUE2_2,
        state_t_REQ_DEBUG_VALUE3_2_RD_DEBUG_VALUE2_3,
        state_t_REQ_DEBUG_VALUE3_3_RD_DEBUG_VALUE3_0,
        state_t_RD_DEBUG_VALUE3_1,
        state_t_RD_DEBUG_VALUE3_2,
        state_t_RD_DEBUG_VALUE3_3,
        state_t_DEBUG_COMMIT,
        state_t_DEBUG_CLR_UPDATE_SETTINGS_BIT,
        state_t_REQ_SYNC_TIME_0,
        state_t_REQ_SYNC_TIME_1,
        state_t_REQ_SYNC_TIME_2,
        state_t_REQ_SYNC_TIME_3_RD_SYNC_TIME_0,
        state_t_RD_SYNC_TIME_1,
        state_t_RD_SYNC_TIME_2,
        state_t_RD_SYNC_TIME_3,
        state_t_SYNC_COMMIT,
        state_t_SYNC_CLR_UPDATE_SETTINGS_BIT
    } state_t;

    state_t state;

    always @ (posedge CLK) begin
        if (!ENABLE) begin
            state <= state_t_REQ_WR_VER_PATCH;
            we <= 1'b0;
            fpga_state_prev <= 16'hFFFF;
            ctl_flags <= 16'd0;
            ctl_flags_cand <= 16'd0;
            set_result <= 16'd0;
            MOD_SETTINGS.UPDATE <= 1'b0;
            PATTERN_SETTINGS.UPDATE <= 1'b0;
            SILENCER_SETTINGS.UPDATE <= 1'b0;
            DEBUG_SETTINGS.UPDATE <= 1'b0;
            SYNC_SETTINGS.UPDATE <= 1'b0;
        end else begin
            case (state)
                state_t_REQ_WR_VER_PATCH: begin
                    we <= 1'b1;
                    din <= {8'd0, params::VersionNumPatch};
                    addr <= params::ADDR_VERSION_NUM_PATCH;
                    state <= state_t_REQ_WR_VER_MINOR;
                end
                state_t_REQ_WR_VER_MINOR: begin
                    din <= {8'd0, params::VersionNumMinor};
                    addr <= params::ADDR_VERSION_NUM_MINOR;
                    state <= state_t_REQ_WR_VER_MAJOR;
                end
                state_t_REQ_WR_VER_MAJOR: begin
                    din <= {8'd0, params::VersionNumMajor};
                    addr <= params::ADDR_VERSION_NUM_MAJOR;
                    state <= state_t_REQ_WR_FUNCTION_BITS;
                end
                state_t_REQ_WR_FUNCTION_BITS: begin
                    din <= {8'd0, function_bits};
                    addr <= params::ADDR_FUNCTION_BITS;
                    state <= state_t_REQ_RD_CTL_FLAG;
                end
                state_t_WR_FPGA_STATE_RD_CTL_FLAG: begin
                    addr <= params::ADDR_FPGA_STATE;
                    if (fpga_state_din != fpga_state_prev) begin
                        we <= 1'b1;
                        din <= fpga_state_din;
                        fpga_state_prev <= fpga_state_din;
                    end else begin
                        we <= 1'b0;
                    end
                    if (ctl_flags[params::CTL_FLAG_BIT_MOD_SET]) begin
                        ctl_flags[params::CTL_FLAG_BIT_MOD_SET] <= 1'b0;
                        state <= state_t_REQ_MOD_REQ_RD_BANK;
                    end else if (ctl_flags[params::CTL_FLAG_BIT_PATTERN_SET]) begin
                        ctl_flags[params::CTL_FLAG_BIT_PATTERN_SET] <= 1'b0;
                        state <= state_t_REQ_PATTERN_REQ_RD_BANK;
                    end else if (ctl_flags[params::CTL_FLAG_BIT_SILENCER_SET]) begin
                        ctl_flags[params::CTL_FLAG_BIT_SILENCER_SET] <= 1'b0;
                        state <= state_t_REQ_SILENCER_FLAG;
                    end else if (ctl_flags[params::CTL_FLAG_BIT_DEBUG_SET]) begin
                        ctl_flags[params::CTL_FLAG_BIT_DEBUG_SET] <= 1'b0;
                        state <= state_t_REQ_DEBUG_VALUE0_0;
                    end else if (ctl_flags[params::CTL_FLAG_BIT_SYNC_SET]) begin
                        ctl_flags[params::CTL_FLAG_BIT_SYNC_SET] <= 1'b0;
                        state <= state_t_REQ_SYNC_TIME_0;
                    end else begin
                        ctl_flags_cand <= dout;
                        if (dout == ctl_flags_cand) begin
                            ctl_flags <= dout;
                            set_result[params::SetResultTransitionInvalidBit] <= 1'b0;
                        end
                        state <= state_t_REQ_RD_CTL_FLAG;
                    end
                end
                state_t_REQ_RD_CTL_FLAG: begin
                    we <= 1'b0;
                    addr <= params::ADDR_CTL_FLAG;
                    state <= state_t_WR_FPGA_STATE_RD_CTL_FLAG;
                end
                state_t_SET_DONE_0: begin
                    we <= 1'b0;
                    state <= state_t_SET_DONE_1;
                end
                state_t_SET_DONE_1: begin
                    addr <= params::ADDR_FPGA_STATE;
                    state <= state_t_REQ_RD_CTL_FLAG;
                end
                state_t_REQ_MOD_REQ_RD_BANK: begin
                    we <= 1'b0;
                    addr <= params::ADDR_MOD_REQ_RD_BANK;
                    state <= state_t_REQ_MOD_TRANSITION_MODE;
                end
                state_t_REQ_MOD_TRANSITION_MODE: begin
                    addr <= params::ADDR_MOD_TRANSITION_MODE;
                    state <= state_t_REQ_MOD_TRANSITION_VALUE_0;
                end
                state_t_REQ_MOD_TRANSITION_VALUE_0: begin
                    addr <= params::ADDR_MOD_TRANSITION_VALUE_0;
                    state <= state_t_REQ_MOD_TRANSITION_VALUE_1_RD_MOD_REQ_RD_BANK;
                end
                state_t_REQ_MOD_TRANSITION_VALUE_1_RD_MOD_REQ_RD_BANK: begin
                    addr <= params::ADDR_MOD_TRANSITION_VALUE_1;
                    mod_stage.REQ_RD_BANK <= dout[0];
                    state <= state_t_REQ_MOD_TRANSITION_VALUE_2_RD_MOD_TRANSITION_MODE;
                end
                state_t_REQ_MOD_TRANSITION_VALUE_2_RD_MOD_TRANSITION_MODE: begin
                    addr <= params::ADDR_MOD_TRANSITION_VALUE_2;
                    mod_stage.TRANSITION_MODE <= dout[7:0];
                    state <= state_t_REQ_MOD_TRANSITION_VALUE_3_RD_MOD_TRANSITION_VALUE_0;
                end
                state_t_REQ_MOD_TRANSITION_VALUE_3_RD_MOD_TRANSITION_VALUE_0: begin
                    addr <= params::ADDR_MOD_TRANSITION_VALUE_3;
                    mod_stage.TRANSITION_VALUE[15:0] <= dout;
                    state <= state_t_REQ_MOD_CYCLE0_RD_MOD_TRANSITION_VALUE_1;
                end
                state_t_REQ_MOD_CYCLE0_RD_MOD_TRANSITION_VALUE_1: begin
                    addr <= params::ADDR_MOD_CYCLE0;
                    mod_stage.TRANSITION_VALUE[31:16] <= dout;
                    state <= state_t_REQ_MOD_CYCLE1_RD_MOD_TRANSITION_VALUE_2;
                end
                state_t_REQ_MOD_CYCLE1_RD_MOD_TRANSITION_VALUE_2: begin
                    addr <= params::ADDR_MOD_CYCLE1;
                    mod_stage.TRANSITION_VALUE[47:32] <= dout;
                    state <= state_t_REQ_MOD_FREQ_DIV0_RD_MOD_TRANSITION_VALUE_3;
                end
                state_t_REQ_MOD_FREQ_DIV0_RD_MOD_TRANSITION_VALUE_3: begin
                    addr <= params::ADDR_MOD_FREQ_DIV0;
                    mod_stage.TRANSITION_VALUE[63:48] <= dout;
                    state <= state_t_REQ_MOD_FREQ_DIV1_RD_MOD_CYCLE0;
                end
                state_t_REQ_MOD_FREQ_DIV1_RD_MOD_CYCLE0: begin
                    addr <= params::ADDR_MOD_FREQ_DIV1;
                    mod_stage.CYCLE[0] <= dout;
                    state <= state_t_REQ_MOD_REP0_RD_MOD_CYCLE1;
                end
                state_t_REQ_MOD_REP0_RD_MOD_CYCLE1: begin
                    addr <= params::ADDR_MOD_REP0;
                    mod_stage.CYCLE[1] <= dout;
                    state <= state_t_REQ_MOD_REP1_RD_MOD_FREQ_DIV0;
                end
                state_t_REQ_MOD_REP1_RD_MOD_FREQ_DIV0: begin
                    addr <= params::ADDR_MOD_REP1;
                    mod_stage.FREQ_DIV[0] <= dout;
                    state <= state_t_RD_MOD_FREQ_DIV1;
                end
                state_t_RD_MOD_FREQ_DIV1: begin
                    mod_stage.FREQ_DIV[1] <= dout;
                    state <= state_t_RD_MOD_REP0;
                end
                state_t_RD_MOD_REP0: begin
                    mod_stage.REP[0] <= dout;
                    state <= state_t_RD_MOD_REP1;
                end
                state_t_RD_MOD_REP1: begin
                    mod_stage.REP[1] <= dout;
                    state <= state_t_MOD_VALIDATE;
                end
                state_t_MOD_VALIDATE: begin
                    set_result[params::CTL_FLAG_BIT_MOD_SET] <= mod_reject;
                    set_result[params::SetResultTransitionInvalidBit] <= set_result[params::SetResultTransitionInvalidBit]
                        | mod_transition_invalid;
                    state <= state_t_MOD_COMMIT;
                end
                state_t_MOD_COMMIT: begin
                    if (!set_result[params::CTL_FLAG_BIT_MOD_SET]) begin
                        MOD_SETTINGS.REQ_RD_BANK <= mod_stage.REQ_RD_BANK;
                        MOD_SETTINGS.TRANSITION_MODE <= mod_stage.TRANSITION_MODE;
                        MOD_SETTINGS.TRANSITION_VALUE <= mod_stage.TRANSITION_VALUE;
                        MOD_SETTINGS.CYCLE[0] <= mod_stage.CYCLE[0];
                        MOD_SETTINGS.CYCLE[1] <= mod_stage.CYCLE[1];
                        MOD_SETTINGS.FREQ_DIV[0] <= mod_stage.FREQ_DIV[0];
                        MOD_SETTINGS.FREQ_DIV[1] <= mod_stage.FREQ_DIV[1];
                        MOD_SETTINGS.REP[0] <= mod_stage.REP[0];
                        MOD_SETTINGS.REP[1] <= mod_stage.REP[1];
                        MOD_SETTINGS.UPDATE <= 1'b1;
                    end
                    we <= 1'b1;
                    addr <= params::ADDR_SILENCER_SET_RESULT;
                    din <= set_result;
                    state <= state_t_MOD_CLR_UPDATE_SETTINGS_BIT;
                end
                state_t_MOD_CLR_UPDATE_SETTINGS_BIT: begin
                    MOD_SETTINGS.UPDATE <= 1'b0;
                    we <= 1'b1;
                    addr <= params::ADDR_CTL_FLAG;
                    din <= ctl_flags;
                    ctl_flags_cand <= ctl_flags;
                    state <= state_t_SET_DONE_0;
                end
                state_t_REQ_PATTERN_REQ_RD_BANK: begin
                    we <= 1'b0;
                    addr <= params::ADDR_PATTERN_REQ_RD_BANK;
                    state <= state_t_REQ_PATTERN_TRANSITION_MODE;
                end
                state_t_REQ_PATTERN_TRANSITION_MODE: begin
                    addr <= params::ADDR_PATTERN_TRANSITION_MODE;
                    state <= state_t_REQ_PATTERN_TRANSITION_VALUE_0;
                end
                state_t_REQ_PATTERN_TRANSITION_VALUE_0: begin
                    addr <= params::ADDR_PATTERN_TRANSITION_VALUE_0;
                    state <= state_t_REQ_PATTERN_TRANSITION_VALUE_1_RD_PATTERN_REQ_RD_BANK;
                end
                state_t_REQ_PATTERN_TRANSITION_VALUE_1_RD_PATTERN_REQ_RD_BANK: begin
                    addr <= params::ADDR_PATTERN_TRANSITION_VALUE_1;
                    pattern_stage.REQ_RD_BANK <= dout[0];
                    state <= state_t_REQ_PATTERN_TRANSITION_VALUE_2_RD_PATTERN_TRANSITION_MODE;
                end
                state_t_REQ_PATTERN_TRANSITION_VALUE_2_RD_PATTERN_TRANSITION_MODE: begin
                    addr <= params::ADDR_PATTERN_TRANSITION_VALUE_2;
                    pattern_stage.TRANSITION_MODE <= dout[7:0];
                    state <= state_t_REQ_PATTERN_TRANSITION_VALUE_3_RD_PATTERN_TRANSITION_VALUE_0;
                end
                state_t_REQ_PATTERN_TRANSITION_VALUE_3_RD_PATTERN_TRANSITION_VALUE_0: begin
                    addr <= params::ADDR_PATTERN_TRANSITION_VALUE_3;
                    pattern_stage.TRANSITION_VALUE[15:0] <= dout;
                    state <= state_t_REQ_PATTERN_MODE0_RD_PATTERN_TRANSITION_VALUE_1;
                end
                state_t_REQ_PATTERN_MODE0_RD_PATTERN_TRANSITION_VALUE_1: begin
                    addr <= params::ADDR_PATTERN_MODE0;
                    pattern_stage.TRANSITION_VALUE[31:16] <= dout;
                    state <= state_t_REQ_PATTERN_MODE1_RD_PATTERN_TRANSITION_VALUE_2;
                end
                state_t_REQ_PATTERN_MODE1_RD_PATTERN_TRANSITION_VALUE_2: begin
                    addr <= params::ADDR_PATTERN_MODE1;
                    pattern_stage.TRANSITION_VALUE[47:32] <= dout;
                    state <= state_t_REQ_PATTERN_CYCLE0_RD_PATTERN_TRANSITION_VALUE_3;
                end
                state_t_REQ_PATTERN_CYCLE0_RD_PATTERN_TRANSITION_VALUE_3: begin
                    addr <= params::ADDR_PATTERN_CYCLE0;
                    pattern_stage.TRANSITION_VALUE[63:48] <= dout;
                    state <= state_t_REQ_PATTERN_CYCLE1_RD_PATTERN_MODE0;
                end
                state_t_REQ_PATTERN_CYCLE1_RD_PATTERN_MODE0: begin
                    addr <= params::ADDR_PATTERN_CYCLE1;
                    pattern_stage.MODE[0] <= dout[0];
                    state <= state_t_REQ_PATTERN_FREQ_DIV0_RD_PATTERN_MODE1;
                end
                state_t_REQ_PATTERN_FREQ_DIV0_RD_PATTERN_MODE1: begin
                    addr <= params::ADDR_PATTERN_FREQ_DIV0;
                    pattern_stage.MODE[1] <= dout[0];
                    state <= state_t_REQ_PATTERN_FREQ_DIV1_RD_PATTERN_CYCLE0;
                end
                state_t_REQ_PATTERN_FREQ_DIV1_RD_PATTERN_CYCLE0: begin
                    addr <= params::ADDR_PATTERN_FREQ_DIV1;
                    pattern_stage.CYCLE[0] <= dout;
                    state <= state_t_REQ_PATTERN_SOUND_SPEED0_RD_PATTERN_CYCLE1;
                end
                state_t_REQ_PATTERN_SOUND_SPEED0_RD_PATTERN_CYCLE1: begin
                    addr <= params::ADDR_PATTERN_SOUND_SPEED0;
                    pattern_stage.CYCLE[1] <= dout;
                    state <= state_t_REQ_PATTERN_SOUND_SPEED1_RD_PATTERN_FREQ_DIV0;
                end
                state_t_REQ_PATTERN_SOUND_SPEED1_RD_PATTERN_FREQ_DIV0: begin
                    addr <= params::ADDR_PATTERN_SOUND_SPEED1;
                    pattern_stage.FREQ_DIV[0] <= dout;
                    state <= state_t_REQ_PATTERN_REP0_RD_PATTERN_FREQ_DIV1;
                end
                state_t_REQ_PATTERN_REP0_RD_PATTERN_FREQ_DIV1: begin
                    addr <= params::ADDR_PATTERN_REP0;
                    pattern_stage.FREQ_DIV[1] <= dout;
                    state <= state_t_REQ_PATTERN_REP1_RD_PATTERN_SOUND_SPEED0;
                end
                state_t_REQ_PATTERN_REP1_RD_PATTERN_SOUND_SPEED0: begin
                    addr <= params::ADDR_PATTERN_REP1;
                    pattern_stage.SOUND_SPEED[0] <= dout;
                    state <= state_t_REQ_PATTERN_NUM_FOCI0_RD_PATTERN_SOUND_SPEED1;
                end
                state_t_REQ_PATTERN_NUM_FOCI0_RD_PATTERN_SOUND_SPEED1: begin
                    addr <= params::ADDR_PATTERN_NUM_FOCI0;
                    pattern_stage.SOUND_SPEED[1] <= dout;
                    state <= state_t_REQ_PATTERN_NUM_FOCI1_RD_PATTERN_REP0;
                end
                state_t_REQ_PATTERN_NUM_FOCI1_RD_PATTERN_REP0: begin
                    addr <= params::ADDR_PATTERN_NUM_FOCI1;
                    pattern_stage.REP[0] <= dout;
                    state <= state_t_RD_PATTERN_REP1;
                end
                state_t_RD_PATTERN_REP1: begin
                    pattern_stage.REP[1] <= dout;
                    state <= state_t_RD_PATTERN_NUM_FOCI0;
                end
                state_t_RD_PATTERN_NUM_FOCI0: begin
                    pattern_stage.NUM_FOCI[0] <= dout[7:0];
                    state <= state_t_RD_PATTERN_NUM_FOCI1;
                end
                state_t_RD_PATTERN_NUM_FOCI1: begin
                    pattern_stage.NUM_FOCI[1] <= dout[7:0];
                    state <= state_t_PATTERN_VALIDATE;
                end
                state_t_PATTERN_VALIDATE: begin
                    set_result[params::CTL_FLAG_BIT_PATTERN_SET] <= pattern_reject;
                    set_result[params::SetResultTransitionInvalidBit] <= set_result[params::SetResultTransitionInvalidBit]
                        | pattern_transition_invalid;
                    state <= state_t_PATTERN_COMMIT;
                end
                state_t_PATTERN_COMMIT: begin
                    if (!set_result[params::CTL_FLAG_BIT_PATTERN_SET]) begin
                        PATTERN_SETTINGS.REQ_RD_BANK <= pattern_stage.REQ_RD_BANK;
                        PATTERN_SETTINGS.TRANSITION_MODE <= pattern_stage.TRANSITION_MODE;
                        PATTERN_SETTINGS.TRANSITION_VALUE <= pattern_stage.TRANSITION_VALUE;
                        PATTERN_SETTINGS.MODE[0] <= pattern_stage.MODE[0];
                        PATTERN_SETTINGS.MODE[1] <= pattern_stage.MODE[1];
                        PATTERN_SETTINGS.CYCLE[0] <= pattern_stage.CYCLE[0];
                        PATTERN_SETTINGS.CYCLE[1] <= pattern_stage.CYCLE[1];
                        PATTERN_SETTINGS.FREQ_DIV[0] <= pattern_stage.FREQ_DIV[0];
                        PATTERN_SETTINGS.FREQ_DIV[1] <= pattern_stage.FREQ_DIV[1];
                        PATTERN_SETTINGS.SOUND_SPEED[0] <= pattern_stage.SOUND_SPEED[0];
                        PATTERN_SETTINGS.SOUND_SPEED[1] <= pattern_stage.SOUND_SPEED[1];
                        PATTERN_SETTINGS.REP[0] <= pattern_stage.REP[0];
                        PATTERN_SETTINGS.REP[1] <= pattern_stage.REP[1];
                        PATTERN_SETTINGS.NUM_FOCI[0] <= pattern_stage.NUM_FOCI[0];
                        PATTERN_SETTINGS.NUM_FOCI[1] <= pattern_stage.NUM_FOCI[1];
                        PATTERN_SETTINGS.UPDATE <= 1'b1;
                    end
                    we <= 1'b1;
                    addr <= params::ADDR_SILENCER_SET_RESULT;
                    din <= set_result;
                    state <= state_t_PATTERN_CLR_UPDATE_SETTINGS_BIT;
                end
                state_t_PATTERN_CLR_UPDATE_SETTINGS_BIT: begin
                    PATTERN_SETTINGS.UPDATE <= 1'b0;
                    we <= 1'b1;
                    addr <= params::ADDR_CTL_FLAG;
                    din <= ctl_flags;
                    ctl_flags_cand <= ctl_flags;
                    state <= state_t_SET_DONE_0;
                end
                state_t_REQ_SILENCER_FLAG: begin
                    we <= 1'b0;
                    addr <= params::ADDR_SILENCER_FLAG;
                    state <= state_t_REQ_SILENCER_UPDATE_RATE_INTENSITY;
                end
                state_t_REQ_SILENCER_UPDATE_RATE_INTENSITY: begin
                    addr <= params::ADDR_SILENCER_UPDATE_RATE_INTENSITY;
                    state <= state_t_REQ_SILENCER_UPDATE_RATE_PHASE;
                end
                state_t_REQ_SILENCER_UPDATE_RATE_PHASE: begin
                    addr <= params::ADDR_SILENCER_UPDATE_RATE_PHASE;
                    state <= state_t_REQ_SILENCER_COMPLETION_STEPS_INTENSITY_RD_SILENCER_FLAG;
                end
                state_t_REQ_SILENCER_COMPLETION_STEPS_INTENSITY_RD_SILENCER_FLAG: begin
                    addr <= params::ADDR_SILENCER_COMPLETION_STEPS_INTENSITY;
                    silencer_stage.FLAG <= dout[7:0];
                    state <= state_t_REQ_SILENCER_COMPLETION_STEPS_PHASE_RD_SILENCER_UPDATE_RATE_INTENSITY;
                end
                state_t_REQ_SILENCER_COMPLETION_STEPS_PHASE_RD_SILENCER_UPDATE_RATE_INTENSITY: begin
                    addr <= params::ADDR_SILENCER_COMPLETION_STEPS_PHASE;
                    silencer_stage.UPDATE_RATE_INTENSITY <= dout;
                    state <= state_t_RD_SILENCER_UPDATE_RATE_PHASE;
                end
                state_t_RD_SILENCER_UPDATE_RATE_PHASE: begin
                    silencer_stage.UPDATE_RATE_PHASE <= dout;
                    state <= state_t_RD_SILENCER_COMPLETION_STEPS_INTENSITY;
                end
                state_t_RD_SILENCER_COMPLETION_STEPS_INTENSITY: begin
                    silencer_stage.COMPLETION_STEPS_INTENSITY <= dout;
                    state <= state_t_RD_SILENCER_COMPLETION_STEPS_PHASE;
                end
                state_t_RD_SILENCER_COMPLETION_STEPS_PHASE: begin
                    silencer_stage.COMPLETION_STEPS_PHASE <= dout;
                    state <= state_t_SILENCER_VALIDATE;
                end
                state_t_SILENCER_VALIDATE: begin
                    set_result[params::CTL_FLAG_BIT_SILENCER_SET] <= silencer_reject;
                    state <= state_t_SILENCER_COMMIT;
                end
                state_t_SILENCER_COMMIT: begin
                    if (!set_result[params::CTL_FLAG_BIT_SILENCER_SET]) begin
                        SILENCER_SETTINGS.FLAG <= silencer_stage.FLAG;
                        SILENCER_SETTINGS.UPDATE_RATE_INTENSITY <= silencer_stage.UPDATE_RATE_INTENSITY;
                        SILENCER_SETTINGS.UPDATE_RATE_PHASE <= silencer_stage.UPDATE_RATE_PHASE;
                        SILENCER_SETTINGS.COMPLETION_STEPS_INTENSITY <= silencer_stage.COMPLETION_STEPS_INTENSITY;
                        SILENCER_SETTINGS.COMPLETION_STEPS_PHASE <= silencer_stage.COMPLETION_STEPS_PHASE;
                        SILENCER_SETTINGS.UPDATE <= 1'b1;
                    end
                    we <= 1'b1;
                    addr <= params::ADDR_SILENCER_SET_RESULT;
                    din <= set_result;
                    state <= state_t_SILENCER_CLR_UPDATE_SETTINGS_BIT;
                end
                state_t_SILENCER_CLR_UPDATE_SETTINGS_BIT: begin
                    SILENCER_SETTINGS.UPDATE <= 1'b0;
                    we <= 1'b1;
                    addr <= params::ADDR_CTL_FLAG;
                    din <= ctl_flags;
                    ctl_flags_cand <= ctl_flags;
                    state <= state_t_SET_DONE_0;
                end
                state_t_REQ_DEBUG_VALUE0_0: begin
                    we <= 1'b0;
                    addr <= params::ADDR_DEBUG_VALUE0_0;
                    state <= state_t_REQ_DEBUG_VALUE0_1;
                end
                state_t_REQ_DEBUG_VALUE0_1: begin
                    addr <= params::ADDR_DEBUG_VALUE0_1;
                    state <= state_t_REQ_DEBUG_VALUE0_2;
                end
                state_t_REQ_DEBUG_VALUE0_2: begin
                    addr <= params::ADDR_DEBUG_VALUE0_2;
                    state <= state_t_REQ_DEBUG_VALUE0_3_RD_DEBUG_VALUE0_0;
                end
                state_t_REQ_DEBUG_VALUE0_3_RD_DEBUG_VALUE0_0: begin
                    addr <= params::ADDR_DEBUG_VALUE0_3;
                    DEBUG_SETTINGS.VALUE[0][15:0] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE1_0_RD_DEBUG_VALUE0_1;
                end
                state_t_REQ_DEBUG_VALUE1_0_RD_DEBUG_VALUE0_1: begin
                    addr <= params::ADDR_DEBUG_VALUE1_0;
                    DEBUG_SETTINGS.VALUE[0][31:16] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE1_1_RD_DEBUG_VALUE0_2;
                end
                state_t_REQ_DEBUG_VALUE1_1_RD_DEBUG_VALUE0_2: begin
                    addr <= params::ADDR_DEBUG_VALUE1_1;
                    DEBUG_SETTINGS.VALUE[0][47:32] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE1_2_RD_DEBUG_VALUE0_3;
                end
                state_t_REQ_DEBUG_VALUE1_2_RD_DEBUG_VALUE0_3: begin
                    addr <= params::ADDR_DEBUG_VALUE1_2;
                    DEBUG_SETTINGS.VALUE[0][63:48] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE1_3_RD_DEBUG_VALUE1_0;
                end
                state_t_REQ_DEBUG_VALUE1_3_RD_DEBUG_VALUE1_0: begin
                    addr <= params::ADDR_DEBUG_VALUE1_3;
                    DEBUG_SETTINGS.VALUE[1][15:0] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE2_0_RD_DEBUG_VALUE1_1;
                end
                state_t_REQ_DEBUG_VALUE2_0_RD_DEBUG_VALUE1_1: begin
                    addr <= params::ADDR_DEBUG_VALUE2_0;
                    DEBUG_SETTINGS.VALUE[1][31:16] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE2_1_RD_DEBUG_VALUE1_2;
                end
                state_t_REQ_DEBUG_VALUE2_1_RD_DEBUG_VALUE1_2: begin
                    addr <= params::ADDR_DEBUG_VALUE2_1;
                    DEBUG_SETTINGS.VALUE[1][47:32] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE2_2_RD_DEBUG_VALUE1_3;
                end
                state_t_REQ_DEBUG_VALUE2_2_RD_DEBUG_VALUE1_3: begin
                    addr <= params::ADDR_DEBUG_VALUE2_2;
                    DEBUG_SETTINGS.VALUE[1][63:48] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE2_3_RD_DEBUG_VALUE2_0;
                end
                state_t_REQ_DEBUG_VALUE2_3_RD_DEBUG_VALUE2_0: begin
                    addr <= params::ADDR_DEBUG_VALUE2_3;
                    DEBUG_SETTINGS.VALUE[2][15:0] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE3_0_RD_DEBUG_VALUE2_1;
                end
                state_t_REQ_DEBUG_VALUE3_0_RD_DEBUG_VALUE2_1: begin
                    addr <= params::ADDR_DEBUG_VALUE3_0;
                    DEBUG_SETTINGS.VALUE[2][31:16] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE3_1_RD_DEBUG_VALUE2_2;
                end
                state_t_REQ_DEBUG_VALUE3_1_RD_DEBUG_VALUE2_2: begin
                    addr <= params::ADDR_DEBUG_VALUE3_1;
                    DEBUG_SETTINGS.VALUE[2][47:32] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE3_2_RD_DEBUG_VALUE2_3;
                end
                state_t_REQ_DEBUG_VALUE3_2_RD_DEBUG_VALUE2_3: begin
                    addr <= params::ADDR_DEBUG_VALUE3_2;
                    DEBUG_SETTINGS.VALUE[2][63:48] <= dout;
                    state <= state_t_REQ_DEBUG_VALUE3_3_RD_DEBUG_VALUE3_0;
                end
                state_t_REQ_DEBUG_VALUE3_3_RD_DEBUG_VALUE3_0: begin
                    addr <= params::ADDR_DEBUG_VALUE3_3;
                    DEBUG_SETTINGS.VALUE[3][15:0] <= dout;
                    state <= state_t_RD_DEBUG_VALUE3_1;
                end
                state_t_RD_DEBUG_VALUE3_1: begin
                    DEBUG_SETTINGS.VALUE[3][31:16] <= dout;
                    state <= state_t_RD_DEBUG_VALUE3_2;
                end
                state_t_RD_DEBUG_VALUE3_2: begin
                    DEBUG_SETTINGS.VALUE[3][47:32] <= dout;
                    state <= state_t_RD_DEBUG_VALUE3_3;
                end
                state_t_RD_DEBUG_VALUE3_3: begin
                    DEBUG_SETTINGS.VALUE[3][63:48] <= dout;
                    state <= state_t_DEBUG_COMMIT;
                end
                state_t_DEBUG_COMMIT: begin
                    DEBUG_SETTINGS.UPDATE <= 1'b1;
                    state <= state_t_DEBUG_CLR_UPDATE_SETTINGS_BIT;
                end
                state_t_DEBUG_CLR_UPDATE_SETTINGS_BIT: begin
                    DEBUG_SETTINGS.UPDATE <= 1'b0;
                    we <= 1'b1;
                    addr <= params::ADDR_CTL_FLAG;
                    din <= ctl_flags;
                    ctl_flags_cand <= ctl_flags;
                    state <= state_t_SET_DONE_0;
                end
                state_t_REQ_SYNC_TIME_0: begin
                    we <= 1'b0;
                    addr <= params::ADDR_SYNC_TIME_0;
                    state <= state_t_REQ_SYNC_TIME_1;
                end
                state_t_REQ_SYNC_TIME_1: begin
                    addr <= params::ADDR_SYNC_TIME_1;
                    state <= state_t_REQ_SYNC_TIME_2;
                end
                state_t_REQ_SYNC_TIME_2: begin
                    addr <= params::ADDR_SYNC_TIME_2;
                    state <= state_t_REQ_SYNC_TIME_3_RD_SYNC_TIME_0;
                end
                state_t_REQ_SYNC_TIME_3_RD_SYNC_TIME_0: begin
                    addr <= params::ADDR_SYNC_TIME_3;
                    SYNC_SETTINGS.SYNC_TIME[15:0] <= dout;
                    state <= state_t_RD_SYNC_TIME_1;
                end
                state_t_RD_SYNC_TIME_1: begin
                    SYNC_SETTINGS.SYNC_TIME[31:16] <= dout;
                    state <= state_t_RD_SYNC_TIME_2;
                end
                state_t_RD_SYNC_TIME_2: begin
                    SYNC_SETTINGS.SYNC_TIME[47:32] <= dout;
                    state <= state_t_RD_SYNC_TIME_3;
                end
                state_t_RD_SYNC_TIME_3: begin
                    SYNC_SETTINGS.SYNC_TIME[63:48] <= dout;
                    state <= state_t_SYNC_COMMIT;
                end
                state_t_SYNC_COMMIT: begin
                    SYNC_SETTINGS.UPDATE <= 1'b1;
                    state <= state_t_SYNC_CLR_UPDATE_SETTINGS_BIT;
                end
                state_t_SYNC_CLR_UPDATE_SETTINGS_BIT: begin
                    SYNC_SETTINGS.UPDATE <= 1'b0;
                    we <= 1'b1;
                    addr <= params::ADDR_CTL_FLAG;
                    din <= ctl_flags;
                    ctl_flags_cand <= ctl_flags;
                    state <= state_t_SET_DONE_0;
                end
                default: begin
                    state <= state_t_WR_FPGA_STATE_RD_CTL_FLAG;
                end
            endcase
        end
    end

    initial begin
        state = state_t_REQ_WR_VER_PATCH;
        we = 1'b0;
        fpga_state_prev = 16'hFFFF;
        ctl_flags = 16'd0;
        ctl_flags_cand = 16'd0;
        set_result = 16'd0;
        MOD_SETTINGS.UPDATE = 1'b0;
        MOD_SETTINGS.REQ_RD_BANK = 1'd0;
        MOD_SETTINGS.TRANSITION_MODE = params::TRANSITION_MODE_SYNC_IDX;
        MOD_SETTINGS.TRANSITION_VALUE = 64'd0;
        MOD_SETTINGS.CYCLE[0] = 16'd1;
        MOD_SETTINGS.CYCLE[1] = 16'd1;
        MOD_SETTINGS.FREQ_DIV[0] = 16'd10;
        MOD_SETTINGS.FREQ_DIV[1] = 16'd10;
        MOD_SETTINGS.REP[0] = 16'hFFFF;
        MOD_SETTINGS.REP[1] = 16'hFFFF;
        PATTERN_SETTINGS.UPDATE = 1'b0;
        PATTERN_SETTINGS.REQ_RD_BANK = 1'd0;
        PATTERN_SETTINGS.TRANSITION_MODE = params::TRANSITION_MODE_SYNC_IDX;
        PATTERN_SETTINGS.TRANSITION_VALUE = 64'd0;
        PATTERN_SETTINGS.MODE[0] = params::EMISSION_TYPE_RAW;
        PATTERN_SETTINGS.MODE[1] = params::EMISSION_TYPE_RAW;
        PATTERN_SETTINGS.CYCLE[0] = 16'd0;
        PATTERN_SETTINGS.CYCLE[1] = 16'd0;
        PATTERN_SETTINGS.FREQ_DIV[0] = 16'hFFFF;
        PATTERN_SETTINGS.FREQ_DIV[1] = 16'hFFFF;
        PATTERN_SETTINGS.SOUND_SPEED[0] = 16'd0;
        PATTERN_SETTINGS.SOUND_SPEED[1] = 16'd0;
        PATTERN_SETTINGS.REP[0] = 16'hFFFF;
        PATTERN_SETTINGS.REP[1] = 16'hFFFF;
        PATTERN_SETTINGS.NUM_FOCI[0] = 8'd1;
        PATTERN_SETTINGS.NUM_FOCI[1] = 8'd1;
        SILENCER_SETTINGS.UPDATE = 1'b0;
        SILENCER_SETTINGS.FLAG = 8'd0;
        SILENCER_SETTINGS.UPDATE_RATE_INTENSITY = 16'd256;
        SILENCER_SETTINGS.UPDATE_RATE_PHASE = 16'd256;
        SILENCER_SETTINGS.COMPLETION_STEPS_INTENSITY = 16'd10;
        SILENCER_SETTINGS.COMPLETION_STEPS_PHASE = 16'd40;
        DEBUG_SETTINGS.UPDATE = 1'b0;
        DEBUG_SETTINGS.VALUE[0] = {params::GPIO_O_TYPE_NONE, 56'd0};
        DEBUG_SETTINGS.VALUE[1] = {params::GPIO_O_TYPE_NONE, 56'd0};
        DEBUG_SETTINGS.VALUE[2] = {params::GPIO_O_TYPE_NONE, 56'd0};
        DEBUG_SETTINGS.VALUE[3] = {params::GPIO_O_TYPE_NONE, 56'd0};
        SYNC_SETTINGS.UPDATE = 1'b0;
        SYNC_SETTINGS.SYNC_TIME = 64'd0;
    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_controller__
    `ifdef __veryl_wavedump_autd3_fpga_test_controller__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_controller.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_cpu_readback__
    `ifdef __veryl_wavedump_autd3_fpga_test_cpu_readback__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_cpu_readback.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
