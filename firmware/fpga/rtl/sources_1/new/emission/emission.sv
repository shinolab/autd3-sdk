module emission #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic [57-1:0] SYS_TIME,
    input var logic UPDATE,
    input var settings::pattern_settings_t PATTERN_SETTINGS,
    emission_bus_if.emission_port EMISSION_BUS,
    emission_bus_if.out_focus_port EMISSION_BUS_FOCUS,
    emission_bus_if.out_raw_port EMISSION_BUS_RAW,
    output_mask_bus_if.out_port OUTPUT_MASK_BUS,
    output var logic [8-1:0] INTENSITY,
    output var logic [8-1:0] PHASE,
    output var logic DOUT_VALID,
    input var logic GPIO_IN [4],
    output var logic STOP,
    output var logic TRANSITION_PENDING,
    output var logic EXT_ACTIVE,
    output var logic [16-1:0] DEBUG_IDX,
    output var logic DEBUG_BANK,
    output var logic [16-1:0] DEBUG_CYCLE
);

    logic mode;

    logic start;

    logic bank;

    logic [16-1:0] idx;

    logic [16-1:0] cycle;

    logic [16-1:0] sound_speed;

    logic [8-1:0] num_foci;

    initial begin
        mode = params::EMISSION_TYPE_RAW;
        start = 1'b0;
        bank = 0;
        idx = 0;
        cycle = 0;
        sound_speed = 0;
        num_foci = 8'd1;
    end

    logic rd_en;

    always_comb rd_en = ((mode) ? ( EMISSION_BUS.RAW_RD_EN ) : ( EMISSION_BUS.FOCUS_RD_EN ));
    always_comb EMISSION_BUS.ADDR = ((mode) ? (
        {EMISSION_BUS.RAW_IDX, EMISSION_BUS.RAW_ADDR[7:2]}
    ) : (
        EMISSION_BUS.FOCUS_IDX
    ));
    always_comb EMISSION_BUS.BANK = bank;
    always_comb EMISSION_BUS.RD_EN = rd_en;
    always_comb OUTPUT_MASK_BUS.RD_EN = rd_en;

    logic update_settings;
    logic [8-1:0] intensity_raw;
    logic [8-1:0] phase_raw;
    logic [8-1:0] intensity_focus;
    logic [8-1:0] phase_focus;
    logic dout_valid_raw;
    logic dout_valid_focus;
    logic [8-1:0] intensity;
    logic [8-1:0] phase;
    logic dout_valid;
    logic [16-1:0] timer_idx [params::NumBanks];
    logic timer_idx_updated [params::NumBanks];
    logic [16-1:0] swapchain_idx [params::NumBanks];
    logic swapchain_bank;
    logic swapchain_stop;

    always_comb intensity = ((mode == params::EMISSION_TYPE_RAW) ? ( intensity_raw ) : ( intensity_focus ));
    always_comb phase = ((mode == params::EMISSION_TYPE_RAW) ? ( phase_raw ) : ( phase_focus ));
    always_comb dout_valid = ((mode == params::EMISSION_TYPE_RAW) ? ( dout_valid_raw ) : ( dout_valid_focus ));

    always_comb DEBUG_IDX = idx;
    always_comb DEBUG_BANK = bank;
    always_comb DEBUG_CYCLE = cycle;

    swapchain_timer swapchain_timer_0 (
        .CLK (CLK),
        .UPDATE_SETTINGS_IN (PATTERN_SETTINGS.UPDATE),
        .SYS_TIME (SYS_TIME),
        .CYCLE (PATTERN_SETTINGS.CYCLE),
        .FREQ_DIV (PATTERN_SETTINGS.FREQ_DIV),
        .IDX (timer_idx),
        .IDX_UPDATED (timer_idx_updated),
        .UPDATE_SETTINGS_OUT (update_settings)
    );

    swapchain swapchain_0 (
        .CLK (CLK),
        .SYS_TIME (SYS_TIME),
        .UPDATE_SETTINGS (update_settings),
        .REQ_RD_BANK (PATTERN_SETTINGS.REQ_RD_BANK),
        .TRANSITION_MODE (PATTERN_SETTINGS.TRANSITION_MODE),
        .TRANSITION_VALUE (PATTERN_SETTINGS.TRANSITION_VALUE),
        .CYCLE (PATTERN_SETTINGS.CYCLE),
        .REP (PATTERN_SETTINGS.REP),
        .SYNC_IDX (timer_idx),
        .IDX_UPDATED (timer_idx_updated),
        .GPIO_IN (GPIO_IN),
        .STOP (swapchain_stop),
        .TRANSITION_PENDING (TRANSITION_PENDING),
        .EXT_ACTIVE (EXT_ACTIVE),
        .BANK (swapchain_bank),
        .IDX (swapchain_idx)
    );

    always_comb STOP = swapchain_stop;

    emission_raw #(
        .DEPTH (DEPTH)
    ) emission_raw_0 (
        .CLK (CLK),
        .START (start),
        .IDX (idx),
        .EMISSION_BUS (EMISSION_BUS_RAW),
        .INTENSITY (intensity_raw),
        .PHASE (phase_raw),
        .DOUT_VALID (dout_valid_raw)
    );

    emission_focus #(
        .DEPTH (DEPTH)
    ) emission_focus_0 (
        .CLK (CLK),
        .START (start),
        .IDX (idx),
        .ATAN_EN (mode == params::EMISSION_TYPE_FOCI),
        .EMISSION_BUS (EMISSION_BUS_FOCUS),
        .SOUND_SPEED (sound_speed),
        .NUM_FOCI (num_foci),
        .INTENSITY (intensity_focus),
        .PHASE (phase_focus),
        .DOUT_VALID (dout_valid_focus)
    );

    always @ (posedge CLK) begin
        if (UPDATE) begin
            if (swapchain_stop == 1'b0) begin
                bank <= swapchain_bank;
                idx <= swapchain_idx[swapchain_bank];
                mode <= PATTERN_SETTINGS.MODE[swapchain_bank];
                sound_speed <= PATTERN_SETTINGS.SOUND_SPEED[swapchain_bank];
                cycle <= PATTERN_SETTINGS.CYCLE[swapchain_bank];
                num_foci <= PATTERN_SETTINGS.NUM_FOCI[swapchain_bank];
            end
            start <= 1'b1;
        end else begin
            start <= 1'b0;
        end
    end

    output_mask #(
        .DEPTH (DEPTH)
    ) output_mask_0 (
        .CLK (CLK),
        .MASK_VALUE (OUTPUT_MASK_BUS.VALUE),
        .DIN_VALID (dout_valid),
        .INTENSITY_IN (intensity),
        .INTENSITY_OUT (INTENSITY),
        .PHASE_IN (phase),
        .PHASE_OUT (PHASE),
        .DOUT_VALID (DOUT_VALID)
    );
endmodule

`ifdef __veryl_test_autd3_fpga_test_emission_foci__
    `ifdef __veryl_wavedump_autd3_fpga_test_emission_foci__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_emission_foci.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_emission_focus__
    `ifdef __veryl_wavedump_autd3_fpga_test_emission_focus__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_emission_focus.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_emission_raw__
    `ifdef __veryl_wavedump_autd3_fpga_test_emission_raw__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_emission_raw.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_output_mask__
    `ifdef __veryl_wavedump_autd3_fpga_test_output_mask__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_output_mask.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
