module modulation #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic [57-1:0] SYS_TIME,
    input var settings::mod_settings_t MOD_SETTINGS,
    input var logic DIN_VALID,
    input var logic [8-1:0] INTENSITY_IN,
    output var logic [8-1:0] INTENSITY_OUT,
    input var logic [8-1:0] PHASE_IN,
    output var logic [8-1:0] PHASE_OUT,
    output var logic DOUT_VALID,
    modulation_bus_if.out_port MOD_BUS,
    phase_corr_bus_if.out_port PHASE_CORR_BUS,
    input var logic GPIO_IN [4],
    output var logic STOP,
    output var logic TRANSITION_PENDING,
    output var logic EXT_ACTIVE,
    output var logic [16-1:0] DEBUG_IDX,
    output var logic DEBUG_BANK
);
    logic update_settings;
    logic stop;
    logic bank;
    logic [16-1:0] sync_idx [params::NumBanks];
    logic idx_updated [params::NumBanks];
    logic [16-1:0] idx [params::NumBanks];

    swapchain_timer swapchain_timer_0 (
        .CLK (CLK),
        .UPDATE_SETTINGS_IN (MOD_SETTINGS.UPDATE),
        .SYS_TIME (SYS_TIME),
        .CYCLE (MOD_SETTINGS.CYCLE),
        .FREQ_DIV (MOD_SETTINGS.FREQ_DIV),
        .IDX (sync_idx),
        .IDX_UPDATED (idx_updated),
        .UPDATE_SETTINGS_OUT (update_settings)
    );

    swapchain swapchain_0 (
        .CLK (CLK),
        .SYS_TIME (SYS_TIME),
        .UPDATE_SETTINGS (update_settings),
        .REQ_RD_BANK (MOD_SETTINGS.REQ_RD_BANK),
        .TRANSITION_MODE (MOD_SETTINGS.TRANSITION_MODE),
        .TRANSITION_VALUE (MOD_SETTINGS.TRANSITION_VALUE),
        .CYCLE (MOD_SETTINGS.CYCLE),
        .REP (MOD_SETTINGS.REP),
        .SYNC_IDX (sync_idx),
        .IDX_UPDATED (idx_updated),
        .GPIO_IN (GPIO_IN),
        .STOP (stop),
        .TRANSITION_PENDING (TRANSITION_PENDING),
        .EXT_ACTIVE (EXT_ACTIVE),
        .BANK (bank),
        .IDX (idx)
    );

    always_comb STOP = stop;

    modulation_multiplier #(
        .DEPTH (DEPTH)
    ) modulation_multiplier_0 (
        .CLK (CLK),
        .DIN_VALID (DIN_VALID),
        .INTENSITY_IN (INTENSITY_IN),
        .INTENSITY_OUT (INTENSITY_OUT),
        .DOUT_VALID (DOUT_VALID),
        .MOD_BUS (MOD_BUS),
        .IDX (idx),
        .BANK (bank),
        .STOP (stop),
        .DEBUG_IDX (DEBUG_IDX),
        .DEBUG_BANK (DEBUG_BANK)
    );

    phase_correction #(
        .DEPTH (DEPTH)
    ) phase_correction_0 (
        .CLK (CLK),
        .PHASE_CORR_BUS (PHASE_CORR_BUS),
        .DIN_VALID (DIN_VALID),
        .PHASE_IN (PHASE_IN),
        .PHASE_OUT (PHASE_OUT)
    );
endmodule

`ifdef __veryl_test_autd3_fpga_test_modulation__
    `ifdef __veryl_wavedump_autd3_fpga_test_modulation__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_modulation.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
