module main #(
    parameter int unsigned DEPTH = 249
) (
    input var logic MRCC_25P6M,
    input var logic RESET,
    input var logic SYNC_IN,
    memory_bus_if.bram_port MEM_BUS,
    input var logic THERMO,
    output var logic FORCE_FAN,
    output var logic PWM_OUT [DEPTH],
    input var logic GPIO_IN_HARD [4],
    output var logic GPIO_OUT [4],
    input var logic FLASH_EOS,
    input var logic [32-1:0] USR_ACCESS,
    output var logic FLASH_SCK,
    output var logic FLASH_CS_N,
    output var logic FLASH_MOSI,
    input var logic FLASH_MISO,
    output var logic ICAP_CLK,
    output var logic ICAP_CSIB,
    output var logic [32-1:0] ICAP_I
);
    cnt_bus_if cnt_bus ();
    phase_corr_bus_if phase_corr_bus ();
    output_mask_bus_if output_mask_bus ();
    modulation_bus_if mod_bus ();
    emission_bus_if emission_bus ();
    pwe_table_bus_if pwe_table_bus ();
    flash_bus_if flash_bus ();

    settings::mod_settings_t mod_settings;
    settings::pattern_settings_t pattern_settings;
    settings::silencer_settings_t silencer_settings;
    settings::sync_settings_t sync_settings;
    settings::debug_settings_t debug_settings;
    settings::sync_ps_settings_t sync_ps_settings;

    logic clk;
    logic locked;

    logic [57-1:0] sys_time;
    logic sync;
    logic skip_one_assert;

    logic [9-1:0] time_cnt;
    logic update;

    logic [8-1:0] intensity;
    logic [8-1:0] phase;
    logic dout_valid;

    logic [8-1:0] intensity_m;
    logic [8-1:0] phase_m;
    logic dout_valid_m;

    logic [8-1:0] intensity_s;
    logic [8-1:0] phase_s;
    logic dout_valid_s;

    logic [9-1:0] pulse_width_e;
    logic [8-1:0] phase_e;
    logic dout_valid_e;

    logic [16-1:0] pattern_idx;
    logic pattern_bank;
    logic [16-1:0] pattern_cycle;
    logic pattern_stopped;
    logic pattern_transition_pending;
    logic pattern_ext_active;
    logic mod_bank;
    logic [16-1:0] mod_idx;
    logic mod_stopped;
    logic mod_transition_pending;
    logic mod_ext_active;
    logic gpio_in_soft [4];
    logic failsafe;
    logic cpu_watchdog_fired;
    logic output_gate;
    logic signed [14-1:0] sync_time_diff;
    logic [8-1:0] sync_resync_count;
    logic ps_fine;
    logic ps_edge;
    logic signed [14-1:0] ps_edge_diff;
    logic signed [16-1:0] ps_rate;
    logic ps_rate_toggle;
    settings::sync_ps_status_t sync_ps_status;
    logic sync_tdc_clk;
    settings::sync_tdc_ctl_t sync_tdc_ctl;
    settings::sync_tdc_status_t sync_tdc_status;
    settings::clk_axi_req_t clk_axi_req;
    settings::clk_axi_resp_t clk_axi_resp;
    logic clk_gate;
    logic [15-1:0] cycle_ticks;
    logic axi_resetn;

    always_comb sync_ps_status.EDGE = ps_edge;
    always_comb sync_ps_status.FINE = ps_fine;
    always_comb sync_ps_status.EDGE_DIFF = ps_edge_diff;
    always_comb sync_ps_status.RATE = ps_rate;

    logic gpio_in_hard_sync [4];
    logic gpio_in [4];
    for (genvar i = 0; i < 4; i++) begin :gen_gpio_in_cdc
        cdc_sync gpio_in_hard_cdc (
            .CLK (clk),
            .D (~GPIO_IN_HARD[i]),
            .Q (gpio_in_hard_sync[i])
        );
        always_comb gpio_in[i] = gpio_in_hard_sync[i] | gpio_in_soft[i];
    end

    logic thermo_sync;
    cdc_sync thermo_cdc (
        .CLK (clk),
        .D (THERMO),
        .Q (thermo_sync)
    );

    logic psclk;
    logic psen;
    logic psincdec;
    logic psdone;

    cdc_sync axi_reset_cdc (
        .CLK (MEM_BUS.BUS_CLK),
        .D (~RESET),
        .Q (axi_resetn)
    );

    clk_wiz clk_wiz (
        .s_axi_aclk (MEM_BUS.BUS_CLK),
        .s_axi_aresetn (axi_resetn),
        .s_axi_awaddr (clk_axi_req.AWADDR),
        .s_axi_awvalid (clk_axi_req.AWVALID),
        .s_axi_awready (clk_axi_resp.AWREADY),
        .s_axi_wdata (clk_axi_req.WDATA),
        .s_axi_wstrb (4'hF),
        .s_axi_wvalid (clk_axi_req.WVALID),
        .s_axi_wready (clk_axi_resp.WREADY),
        .s_axi_bresp (),
        .s_axi_bvalid (clk_axi_resp.BVALID),
        .s_axi_bready (clk_axi_req.BREADY),
        .s_axi_araddr ('0),
        .s_axi_arvalid (1'b0),
        .s_axi_arready (),
        .s_axi_rdata (),
        .s_axi_rresp (),
        .s_axi_rvalid (),
        .s_axi_rready (1'b0),
        .clk_in1 (MRCC_25P6M),
        .clk_out1 (clk),
        .clk_out2 (psclk),
        .psclk (psclk),
        .psen (psen),
        .psincdec (psincdec),
        .psdone (psdone),
        .locked (locked)
    );

    logic locked_sync;

    cdc_sync locked_cdc (
        .CLK (clk),
        .D (locked),
        .Q (locked_sync)
    );

    memory memory_0 (
        .CLK (clk),
        .MEM_BUS (MEM_BUS),
        .CNT_BUS (cnt_bus),
        .PHASE_CORR_BUS (phase_corr_bus),
        .OUTPUT_MASK_BUS (output_mask_bus),
        .MOD_BUS (mod_bus),
        .EMISSION_BUS (emission_bus),
        .PWE_TABLE_BUS (pwe_table_bus),
        .FLASH_BUS (flash_bus),
        .CPU_WATCHDOG_FIRED (cpu_watchdog_fired),
        .SYNC_PS_SETTINGS (sync_ps_settings),
        .SYNC_PS_STATUS (sync_ps_status),
        .SYNC_TDC_CLK (sync_tdc_clk),
        .SYNC_TDC_CTL (sync_tdc_ctl),
        .SYNC_TDC_STATUS (sync_tdc_status),
        .CLK_LOCKED (locked),
        .CLK_AXI_REQ (clk_axi_req),
        .CLK_AXI_RESP (clk_axi_resp),
        .CLK_GATE (clk_gate),
        .CYCLE_TICKS (cycle_ticks)
    );

    sync_tdc sync_tdc_0 (
        .CLK (clk),
        .BUS_CLK (MEM_BUS.BUS_CLK),
        .RESET (~(locked_sync & locked)),
        .SYNC_IN (SYNC_IN),
        .CTL (sync_tdc_ctl),
        .TDC_CLK (sync_tdc_clk),
        .STATUS (sync_tdc_status)
    );

    always_comb output_gate = failsafe | cpu_watchdog_fired | clk_gate;

    always_comb ICAP_CLK = clk;

    flash flash_0 (
        .CLK (clk),
        .LOCKED (locked_sync),
        .EOS (FLASH_EOS),
        .USR_ACCESS (USR_ACCESS),
        .FLASH_BUS (flash_bus),
        .SCK (FLASH_SCK),
        .CS_N (FLASH_CS_N),
        .MOSI (FLASH_MOSI),
        .MISO (FLASH_MISO),
        .ICAP_CSIB (ICAP_CSIB),
        .ICAP_I (ICAP_I)
    );

    controller controller_0 (
        .CLK (clk),
        .ENABLE (locked_sync),
        .THERMO (thermo_sync),
        .PATTERN_BANK (pattern_bank),
        .MOD_BANK (mod_bank),
        .PATTERN_EXT_ACTIVE (pattern_ext_active),
        .MOD_EXT_ACTIVE (mod_ext_active),
        .PATTERN_CYCLE (pattern_cycle),
        .PATTERN_STOPPED (pattern_stopped),
        .MOD_STOPPED (mod_stopped),
        .PATTERN_TRANSITION_PENDING (pattern_transition_pending),
        .MOD_TRANSITION_PENDING (mod_transition_pending),
        .SYNC_RESYNC_COUNT (sync_resync_count),
        .cnt_bus (cnt_bus),
        .MOD_SETTINGS (mod_settings),
        .PATTERN_SETTINGS (pattern_settings),
        .SILENCER_SETTINGS (silencer_settings),
        .SYNC_SETTINGS (sync_settings),
        .DEBUG_SETTINGS (debug_settings),
        .FORCE_FAN (FORCE_FAN),
        .FAILSAFE (failsafe),
        .GPIO_IN (gpio_in_soft)
    );

    synchronizer synchronizer_0 (
        .CLK (clk),
        .SYNC_SETTINGS (sync_settings),
        .CYCLE_TICKS (cycle_ticks),
        .SYNC_IN (SYNC_IN),
        .SYS_TIME (sys_time),
        .SYNC (sync),
        .SKIP_ONE_ASSERT (skip_one_assert),
        .SYNC_TIME_DIFF (sync_time_diff),
        .SYNC_RESYNC_COUNT (sync_resync_count),
        .PS_ENABLE (sync_ps_settings.ENABLE),
        .PS_FINE (ps_fine),
        .PS_EDGE (ps_edge),
        .PS_EDGE_DIFF (ps_edge_diff)
    );

    sync_ps_ctrl sync_ps_ctrl_0 (
        .CLK (clk),
        .SETTINGS (sync_ps_settings),
        .EDGE (ps_edge),
        .FINE (ps_fine),
        .EDGE_DIFF (ps_edge_diff),
        .RATE (ps_rate),
        .RATE_TOGGLE (ps_rate_toggle)
    );

    sync_ps_nco sync_ps_nco_0 (
        .PSCLK (psclk),
        .RATE (ps_rate),
        .RATE_TOGGLE (ps_rate_toggle),
        .PSDONE (psdone),
        .PSEN (psen),
        .PSINCDEC (psincdec)
    );

    time_cnt_generator time_cnt_generator_0 (
        .CLK (clk),
        .SYS_TIME (sys_time),
        .SKIP_ONE_ASSERT (skip_one_assert),
        .TIME_CNT (time_cnt),
        .UPDATE (update)
    );

    emission #(
        .DEPTH (DEPTH)
    ) emission_0 (
        .CLK (clk),
        .SYS_TIME (sys_time),
        .UPDATE (update),
        .PATTERN_SETTINGS (pattern_settings),
        .EMISSION_BUS (emission_bus),
        .EMISSION_BUS_FOCUS (emission_bus),
        .EMISSION_BUS_RAW (emission_bus),
        .OUTPUT_MASK_BUS (output_mask_bus),
        .INTENSITY (intensity),
        .PHASE (phase),
        .GPIO_IN (gpio_in),
        .STOP (pattern_stopped),
        .TRANSITION_PENDING (pattern_transition_pending),
        .EXT_ACTIVE (pattern_ext_active),
        .DOUT_VALID (dout_valid),
        .DEBUG_IDX (pattern_idx),
        .DEBUG_BANK (pattern_bank),
        .DEBUG_CYCLE (pattern_cycle)
    );

    modulation #(
        .DEPTH (DEPTH)
    ) modulation_0 (
        .CLK (clk),
        .SYS_TIME (sys_time),
        .MOD_SETTINGS (mod_settings),
        .DIN_VALID (dout_valid),
        .INTENSITY_IN (intensity),
        .INTENSITY_OUT (intensity_m),
        .PHASE_IN (phase),
        .PHASE_OUT (phase_m),
        .DOUT_VALID (dout_valid_m),
        .MOD_BUS (mod_bus),
        .PHASE_CORR_BUS (phase_corr_bus),
        .GPIO_IN (gpio_in),
        .STOP (mod_stopped),
        .TRANSITION_PENDING (mod_transition_pending),
        .EXT_ACTIVE (mod_ext_active),
        .DEBUG_IDX (mod_idx),
        .DEBUG_BANK (mod_bank)
    );

    silencer #(
        .DEPTH (DEPTH)
    ) silencer_0 (
        .CLK (clk),
        .DIN_VALID (dout_valid_m),
        .SILENCER_SETTINGS (silencer_settings),
        .INTENSITY_IN (intensity_m),
        .PHASE_IN (phase_m),
        .INTENSITY_OUT (intensity_s),
        .PHASE_OUT (phase_s),
        .DOUT_VALID (dout_valid_s)
    );

    pulse_width_encoder #(
        .DEPTH (DEPTH)
    ) pulse_width_encoder_0 (
        .CLK (clk),
        .PWE_TABLE_BUS (pwe_table_bus),
        .FAILSAFE (output_gate),
        .DIN_VALID (dout_valid_s),
        .INTENSITY_IN (intensity_s),
        .PHASE_IN (phase_s),
        .PULSE_WIDTH_OUT (pulse_width_e),
        .PHASE_OUT (phase_e),
        .DOUT_VALID (dout_valid_e)
    );

    pwm #(
        .DEPTH (DEPTH)
    ) pwm_0 (
        .CLK (clk),
        .TIME_CNT (time_cnt),
        .UPDATE (update),
        .DIN_VALID (dout_valid_e),
        .PULSE_WIDTH (pulse_width_e),
        .PHASE (phase_e),
        .PWM_OUT (PWM_OUT)
    );

    gpio_output #(
        .DEPTH (DEPTH)
    ) gpio_output_0 (
        .CLK (clk),
        .DEBUG_SETTINGS (debug_settings),
        .TIME_CNT (time_cnt),
        .SYS_TIME (sys_time),
        .SYNC_TIME_DIFF (sync_time_diff),
        .PWM_OUT (PWM_OUT),
        .THERMO (thermo_sync),
        .FORCE_FAN (FORCE_FAN),
        .SYNC (sync),
        .SYNC_IN_RAW (SYNC_IN),
        .PATTERN_BANK (pattern_bank),
        .MOD_BANK (mod_bank),
        .PATTERN_IDX (pattern_idx),
        .MOD_IDX (mod_idx),
        .PATTERN_CYCLE (pattern_cycle),
        .GPIO_OUT (GPIO_OUT)
    );

endmodule
