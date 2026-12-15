(* use_dsp = "no" *)
module sync_ps_ctrl (
    input var logic CLK,
    input var settings::sync_ps_settings_t SETTINGS,
    input var logic EDGE,
    input var logic FINE,
    input var logic signed [14-1:0] EDGE_DIFF,
    output var logic signed [16-1:0] RATE,
    output var logic RATE_TOGGLE
);
    localparam int RateMax = 18000;
    localparam int IntegMax = RateMax * 256;
    localparam int FreqWindow = 16;
    localparam int ErrMax = 31;

    logic signed [32-1:0] integ;

    logic signed [16-1:0] rate;

    logic rate_toggle;

    initial begin
        integ = '0;
        rate = '0;
        rate_toggle = 1'b0;
    end

    always_comb RATE = rate;
    always_comb RATE_TOGGLE = rate_toggle;

    logic signed [15-1:0] err_raw;
    logic signed [6-1:0] err;
    always_comb err_raw = (15'(EDGE_DIFF)) * 15'sd2 + 15'sd1;
    always_comb err = ((err_raw > ErrMax) ? ( 6'(ErrMax) ) : (err_raw < -ErrMax) ? ( 6'(-ErrMax) ) : ( 6'(err_raw) ));

    logic in_freq_window;
    always_comb in_freq_window = (EDGE_DIFF <= FreqWindow) && (EDGE_DIFF >= -FreqWindow);

    logic [16-1:0] gain;
    always_comb gain = ((FINE) ? ( SETTINGS.KI ) : (in_freq_window) ? ( SETTINGS.KF ) : ( 16'd0 ));

    logic signed [23-1:0] integ_delta;
    logic signed [33-1:0] integ_sum;
    logic signed [32-1:0] integ_next;
    always_comb integ_delta = err * $signed({1'b0, gain});
    always_comb integ_sum = (33'(integ)) + (33'(integ_delta));
    always_comb integ_next = ((integ_sum > IntegMax) ? (
        32'(IntegMax)
    ) : (integ_sum < -IntegMax) ? (
        32'(-IntegMax)
    ) : (
        32'(integ_sum)
    ));

    logic signed [23-1:0] prop;
    logic signed [24-1:0] rate_sum;
    logic signed [16-1:0] rate_next;
    always_comb prop = ((FINE) ? ( err * $signed({1'b0, SETTINGS.KP}) ) : ( 23'sd0 ));
    always_comb rate_sum = integ_next[31:8] + (24'(prop));
    always_comb rate_next = ((rate_sum > RateMax) ? (
        16'(RateMax)
    ) : (rate_sum < -RateMax) ? (
        16'(-RateMax)
    ) : (
        16'(rate_sum)
    ));

    always @ (posedge CLK) begin
        if (SETTINGS.UPDATE) begin
            if (~SETTINGS.ENABLE) begin
                integ <= '0;
                rate <= 16'sd0;
                rate_toggle <= ~rate_toggle;
            end
        end else if (EDGE & SETTINGS.ENABLE) begin
            integ <= integ_next;
            rate <= rate_next;
            rate_toggle <= ~rate_toggle;
        end
    end
endmodule
