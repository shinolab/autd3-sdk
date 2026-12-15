module silencer #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic DIN_VALID,
    input var settings::silencer_settings_t SILENCER_SETTINGS,
    input var logic [8-1:0] INTENSITY_IN,
    input var logic [8-1:0] PHASE_IN,
    output var logic [8-1:0] INTENSITY_OUT,
    output var logic [8-1:0] PHASE_OUT,
    output var logic DOUT_VALID
);
    logic is_fixed_update_rate;
    logic [16-1:0] update_rate_intensity;
    logic [16-1:0] update_rate_phase;
    logic [16-1:0] var_update_rate_intensity;
    logic [16-1:0] var_update_rate_phase;
    logic dout_valid;
    logic [8-1:0] intensity;
    logic [8-1:0] phase;

    always_comb is_fixed_update_rate = SILENCER_SETTINGS.FLAG[params::SILENCER_FLAG_BIT_FIXED_UPDATE_RATE_MODE];

    always_comb update_rate_intensity = ((is_fixed_update_rate) ? (
        SILENCER_SETTINGS.UPDATE_RATE_INTENSITY
    ) : (
        var_update_rate_intensity
    ));
    always_comb update_rate_phase = ((is_fixed_update_rate) ? (
        SILENCER_SETTINGS.UPDATE_RATE_PHASE
    ) : (
        var_update_rate_phase
    ));

    step_calculator #(
        .DEPTH (DEPTH)
    ) step_calculator_0 (
        .CLK (CLK),
        .DIN_VALID (DIN_VALID),
        .COMPLETION_STEPS_INTENSITY (SILENCER_SETTINGS.COMPLETION_STEPS_INTENSITY),
        .COMPLETION_STEPS_PHASE (SILENCER_SETTINGS.COMPLETION_STEPS_PHASE),
        .INTENSITY (INTENSITY_IN),
        .PHASE (PHASE_IN),
        .UPDATE_RATE_INTENSITY (var_update_rate_intensity),
        .UPDATE_RATE_PHASE (var_update_rate_phase),
        .INTENSITY_OUT (intensity),
        .PHASE_OUT (phase),
        .DOUT_VALID (dout_valid)
    );

    interpolator #(
        .DEPTH (DEPTH)
    ) interpolator_0 (
        .CLK (CLK),
        .DIN_VALID (dout_valid),
        .UPDATE_RATE_INTENSITY (update_rate_intensity),
        .UPDATE_RATE_PHASE (update_rate_phase),
        .INTENSITY_IN (intensity),
        .PHASE_IN (phase),
        .INTENSITY_OUT (INTENSITY_OUT),
        .PHASE_OUT (PHASE_OUT),
        .DOUT_VALID (DOUT_VALID)
    );
endmodule

`ifdef __veryl_test_autd3_fpga_test_silencer_fixed_completion_steps__
    `ifdef __veryl_wavedump_autd3_fpga_test_silencer_fixed_completion_steps__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_silencer_fixed_completion_steps.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_silencer_fixed_update_rate__
    `ifdef __veryl_wavedump_autd3_fpga_test_silencer_fixed_update_rate__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_silencer_fixed_update_rate.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
