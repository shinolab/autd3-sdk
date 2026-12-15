module focus_calc (
    input var logic CLK,
    input var logic DIN_VALID,
    input var logic signed [18-1:0] FOCUS_X,
    input var logic signed [18-1:0] FOCUS_Y,
    input var logic signed [18-1:0] FOCUS_Z,
    input var logic signed [16-1:0] TRANS_X,
    input var logic signed [16-1:0] TRANS_Y,
    input var logic [16-1:0] SOUND_SPEED,
    input var logic [8-1:0] OFFSET,
    output var logic [8-1:0] SIN,
    output var logic [8-1:0] COS,
    output var logic DOUT_VALID
);
    localparam int unsigned FrontLatency = 2 + 3 + 2 + 2;

    logic signed [18-1:0] dx;
    logic signed [18-1:0] dy;
    logic [36-1:0] dx2;
    logic [36-1:0] dy2;
    logic [36-1:0] dz2;
    logic [36-1:0] dxy2;
    logic [36-1:0] d2;
    logic [24-1:0] sqrt_dout;
    logic [48-1:0] div_dout;
    logic front_valid;
    logic sqrt_valid;
    logic dout_valid;
    logic [8-1:0] phase;

    delay_fifo #(
        .WIDTH (1),
        .DEPTH (FrontLatency)
    ) fifo_front (
        .CLK (CLK),
        .DIN (DIN_VALID),
        .DOUT (front_valid)
    );

    always_comb DOUT_VALID = dout_valid;

    addsub #(
        .WIDTH (18)
    ) addsub_x (
        .CLK (CLK),
        .A (FOCUS_X),
        .B ({2'b00, TRANS_X}),
        .ADD (1'b0),
        .S (dx)
    );

    addsub #(
        .WIDTH (18)
    ) addsub_y (
        .CLK (CLK),
        .A (FOCUS_Y),
        .B ({2'b00, TRANS_Y}),
        .ADD (1'b0),
        .S (dy)
    );

    mult #(
        .WIDTH_A (18),
        .WIDTH_B (18)
    ) mult_x (
        .CLK (CLK),
        .A (dx),
        .B (dx),
        .P (dx2)
    );

    mult #(
        .WIDTH_A (18),
        .WIDTH_B (18)
    ) mult_y (
        .CLK (CLK),
        .A (dy),
        .B (dy),
        .P (dy2)
    );

    mult #(
        .WIDTH_A (18),
        .WIDTH_B (18)
    ) mult_z (
        .CLK (CLK),
        .A (FOCUS_Z),
        .B (FOCUS_Z),
        .P (dz2)
    );

    addsub #(
        .WIDTH (36)
    ) addsub_xy2 (
        .CLK (CLK),
        .A (dx2),
        .B (dy2),
        .ADD (1'b1),
        .S (dxy2)
    );

    addsub #(
        .WIDTH (36)
    ) addsub_xyz2 (
        .CLK (CLK),
        .A (dxy2),
        .B (dz2),
        .ADD (1'b1),
        .S (d2)
    );

    `ifdef AUTD3_NATIVE_SIM
    sqrt_36_model sqrt_36_inst (
        .aclk (CLK),
        .s_axis_cartesian_tvalid (1'b1),
        .s_axis_cartesian_tuser (front_valid),
        .s_axis_cartesian_tdata ({4'd0, d2}),
        .m_axis_dout_tvalid (),
        .m_axis_dout_tuser (sqrt_valid),
        .m_axis_dout_tdata (sqrt_dout)
    );
    `else
    sqrt_36 sqrt_36_inst (
        .aclk (CLK),
        .s_axis_cartesian_tvalid (1'b1),
        .s_axis_cartesian_tuser (front_valid),
        .s_axis_cartesian_tdata ({4'd0, d2}),
        .m_axis_dout_tvalid (),
        .m_axis_dout_tuser (sqrt_valid),
        .m_axis_dout_tdata (sqrt_dout)
    );
    `endif

    `ifdef AUTD3_NATIVE_SIM
    div_32_16_model div_32_16_quo (
        .s_axis_dividend_tdata ({sqrt_dout[17:0], 14'd0}),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser (sqrt_valid),
        .s_axis_divisor_tdata (SOUND_SPEED),
        .s_axis_divisor_tvalid (1'b1),
        .aclk (CLK),
        .m_axis_dout_tdata (div_dout),
        .m_axis_dout_tuser (dout_valid),
        .m_axis_dout_tvalid ()
    );
    `else
    div_32_16 div_32_16_quo (
        .s_axis_dividend_tdata ({sqrt_dout[17:0], 14'd0}),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser (sqrt_valid),
        .s_axis_divisor_tdata (SOUND_SPEED),
        .s_axis_divisor_tvalid (1'b1),
        .aclk (CLK),
        .m_axis_dout_tdata (div_dout),
        .m_axis_dout_tuser (dout_valid),
        .m_axis_dout_tvalid ()
    );
    `endif

    always_comb phase = div_dout[23:16] + OFFSET;

    `ifdef AUTD3_NATIVE_SIM
    sin_table_model sin_table_inst (
        .a (phase),
        .dpra (phase + 8'd64),
        .spo (SIN),
        .dpo (COS)
    );
    `else
    sin_table sin_table_inst (
        .a (phase),
        .d (8'd0),
        .dpra (phase + 8'd64),
        .clk (CLK),
        .we (1'b0),
        .spo (SIN),
        .dpo (COS)
    );
    `endif
endmodule
