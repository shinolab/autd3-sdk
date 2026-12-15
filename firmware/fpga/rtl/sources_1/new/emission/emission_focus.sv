module emission_focus #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic START,
    input var logic [16-1:0] IDX,
    input var logic ATAN_EN,
    emission_bus_if.out_focus_port EMISSION_BUS,
    input var logic [16-1:0] SOUND_SPEED,
    input var logic [8-1:0] NUM_FOCI,
    output var logic [8-1:0] INTENSITY,
    output var logic [8-1:0] PHASE,
    output var logic DOUT_VALID
);
    localparam int unsigned AdderLatency = 3;
    localparam int unsigned BackLatency = 3;

    typedef enum logic [4-1:0] {
        state_t_IDLE,
        state_t_WAIT_IDX_0,
        state_t_WAIT_IDX_1,
        state_t_WAIT_MEM_LOAD_0,
        state_t_WAIT_MEM_LOAD_1,
        state_t_WAIT_MEM_LOAD_2,
        state_t_INPUT_FOCUS,
        state_t_WAIT_CALC,
        state_t_OUTPUT
    } state_t;

    logic first_din;
    logic focus_dout_valid;
    logic adder_valid;
    logic div_valid;
    logic first_ready;

    logic [24-1:0] idx_product;
    logic [16-1:0] base_idx;
    logic [16-1:0] idx;

    logic [8-1:0] phase_out;
    logic dout_valid;

    logic [8-1:0] tr_idx;
    logic signed [16-1:0] trans_x;
    logic signed [16-1:0] trans_y;

    logic [8-1:0] num_foci;
    logic signed [18-1:0] focus_x [params::NumFociMax];
    logic signed [18-1:0] focus_y [params::NumFociMax];
    logic signed [18-1:0] focus_z [params::NumFociMax];
    logic [8-1:0] intensity_or_offset [params::NumFociMax];

    logic [8-1:0] cnt;
    logic [$clog2(DEPTH)-1:0] output_cnt;

    logic [8-1:0] cos [params::NumFociMax];
    logic [8-1:0] sin [params::NumFociMax];

    state_t state;

    initial begin
        tr_idx = 0;
        state = state_t_IDLE;
    end

    always_comb INTENSITY = intensity_or_offset[0];
    always_comb PHASE = phase_out;
    always_comb DOUT_VALID = dout_valid;

    `ifdef AUTD3_NATIVE_SIM
    dist_mem_tr_model dist_mem_tr_inst (
        .a (tr_idx),
        .spo ({trans_x, trans_y})
    );
    `else
    dist_mem_tr dist_mem_tr_inst (
        .a (tr_idx),
        .spo ({trans_x, trans_y})
    );
    `endif

    mult #(
        .WIDTH_A (16),
        .WIDTH_B (8)
    ) mult_idx (
        .CLK (CLK),
        .A (IDX),
        .B (NUM_FOCI),
        .P (idx_product)
    );

    always_comb base_idx = idx_product[15:0];

    always_comb EMISSION_BUS.FOCUS_IDX = idx;
    always_comb EMISSION_BUS.FOCUS_RD_EN = (state == state_t_WAIT_MEM_LOAD_0) | (state == state_t_WAIT_MEM_LOAD_1)
        | (state == state_t_WAIT_MEM_LOAD_2) | (state == state_t_INPUT_FOCUS);

    always @ (posedge CLK) begin
        case (state)
            state_t_IDLE: begin
                dout_valid <= 1'b0;
                if (START) begin
                    num_foci <= NUM_FOCI;
                    state <= state_t_WAIT_IDX_0;
                end
            end
            state_t_WAIT_IDX_0: begin
                state <= state_t_WAIT_IDX_1;
            end
            state_t_WAIT_IDX_1: begin
                state <= state_t_WAIT_MEM_LOAD_0;
            end
            state_t_WAIT_MEM_LOAD_0: begin
                idx <= base_idx;
                state <= state_t_WAIT_MEM_LOAD_1;
            end
            state_t_WAIT_MEM_LOAD_1: begin
                idx <= idx + 1;
                state <= state_t_WAIT_MEM_LOAD_2;
            end
            state_t_WAIT_MEM_LOAD_2: begin
                idx <= idx + 1;
                cnt <= 0;
                state <= state_t_INPUT_FOCUS;
            end
            state_t_INPUT_FOCUS: begin
                idx <= idx + 1;
                cnt <= cnt + 1;

                focus_x[cnt] <= EMISSION_BUS.VALUE[17:0];
                focus_y[cnt] <= EMISSION_BUS.VALUE[35:18];
                focus_z[cnt] <= EMISSION_BUS.VALUE[53:36];
                intensity_or_offset[cnt] <= EMISSION_BUS.VALUE[61:54];

                if (cnt == params::NumFociMax - 1) begin
                    tr_idx <= 0;
                    state <= state_t_WAIT_CALC;
                end
            end
            state_t_WAIT_CALC: begin
                cnt <= cnt + 1;
                tr_idx <= tr_idx + 1;
                if (first_ready) begin
                    output_cnt <= 0;
                    state <= state_t_OUTPUT;
                end
            end
            state_t_OUTPUT: begin
                cnt <= cnt + 1;
                tr_idx <= tr_idx + 1;
                output_cnt <= output_cnt + 1;
                dout_valid <= 1'b1;
                if (output_cnt == DEPTH - 1) begin
                    state <= state_t_IDLE;
                end
            end
            default: begin
                state <= state_t_IDLE;
            end
        endcase
    end

    focus_calc focus_calc_0 (
        .CLK (CLK),
        .DIN_VALID (first_din),
        .FOCUS_X (focus_x[0]),
        .FOCUS_Y (focus_y[0]),
        .FOCUS_Z (focus_z[0]),
        .TRANS_X (trans_x),
        .TRANS_Y (trans_y),
        .SOUND_SPEED (SOUND_SPEED),
        .OFFSET (8'd0),
        .SIN (sin[0]),
        .COS (cos[0]),
        .DOUT_VALID (focus_dout_valid)
    );

    for (genvar i = 1; i < params::NumFociMax; i++) begin :gen_focus_calc
        logic active;
        logic [8-1:0] sin_raw;
        logic [8-1:0] cos_raw;
        always_comb active = num_foci > 8'(i);
        always_comb sin[i] = ((active) ? ( sin_raw ) : ( 8'd0 ));
        always_comb cos[i] = ((active) ? ( cos_raw ) : ( 8'd0 ));
        focus_calc focus_calc_inst (
            .CLK (CLK),
            .DIN_VALID (1'b0),
            .FOCUS_X (focus_x[i]),
            .FOCUS_Y (focus_y[i]),
            .FOCUS_Z (focus_z[i]),
            .TRANS_X (((active) ? ( trans_x ) : ( 16'sd0 ))),
            .TRANS_Y (((active) ? ( trans_y ) : ( 16'sd0 ))),
            .SOUND_SPEED (SOUND_SPEED),
            .OFFSET (intensity_or_offset[i]),
            .SIN (sin_raw),
            .COS (cos_raw),
            .DOUT_VALID ()
        );
    end

    logic [9-1:0] sin_01;
    logic [9-1:0] sin_23;
    logic [9-1:0] sin_45;
    logic [9-1:0] sin_67;
    logic [9-1:0] cos_01;
    logic [9-1:0] cos_23;
    logic [9-1:0] cos_45;
    logic [9-1:0] cos_67;
    logic [10-1:0] sin_0123;
    logic [10-1:0] sin_4567;
    logic [10-1:0] cos_0123;
    logic [10-1:0] cos_4567;
    logic [11-1:0] sin_acc;
    logic [11-1:0] cos_acc;
    logic [24-1:0] sin_div;
    logic [24-1:0] cos_div;
    logic [8-1:0] sin_ave;
    logic [8-1:0] cos_ave;

    always_comb sin_ave = sin_div[15:8];
    always_comb cos_ave = cos_div[15:8];

    `ifdef AUTD3_NATIVE_SIM
    div_16_8_model div_16_8_sin (
        .s_axis_dividend_tdata ({5'd0, sin_acc}),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser (adder_valid),
        .s_axis_divisor_tdata (num_foci),
        .s_axis_divisor_tvalid (1'b1),
        .aclk (CLK),
        .m_axis_dout_tdata (sin_div),
        .m_axis_dout_tuser (div_valid),
        .m_axis_dout_tvalid ()
    );
    `else
    div_16_8 div_16_8_sin (
        .s_axis_dividend_tdata ({5'd0, sin_acc}),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser (adder_valid),
        .s_axis_divisor_tdata (num_foci),
        .s_axis_divisor_tvalid (1'b1),
        .aclk (CLK),
        .m_axis_dout_tdata (sin_div),
        .m_axis_dout_tuser (div_valid),
        .m_axis_dout_tvalid ()
    );
    `endif

    `ifdef AUTD3_NATIVE_SIM
    div_16_8_model div_16_8_cos (
        .s_axis_dividend_tdata ({5'd0, cos_acc}),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser (1'b0),
        .s_axis_divisor_tdata (num_foci),
        .s_axis_divisor_tvalid (1'b1),
        .aclk (CLK),
        .m_axis_dout_tdata (cos_div),
        .m_axis_dout_tuser (),
        .m_axis_dout_tvalid ()
    );
    `else
    div_16_8 div_16_8_cos (
        .s_axis_dividend_tdata ({5'd0, cos_acc}),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser (1'b0),
        .s_axis_divisor_tdata (num_foci),
        .s_axis_divisor_tvalid (1'b1),
        .aclk (CLK),
        .m_axis_dout_tdata (cos_div),
        .m_axis_dout_tuser (),
        .m_axis_dout_tvalid ()
    );
    `endif

    always_comb first_din = (state == state_t_INPUT_FOCUS) & (cnt == params::NumFociMax - 1);

    delay_fifo #(
        .WIDTH (1),
        .DEPTH (AdderLatency)
    ) fifo_adder (
        .CLK (CLK),
        .DIN (focus_dout_valid),
        .DOUT (adder_valid)
    );

    delay_fifo #(
        .WIDTH (1),
        .DEPTH (BackLatency)
    ) fifo_back (
        .CLK (CLK),
        .DIN (div_valid),
        .DOUT (first_ready)
    );

    logic [14-1:0] atan_key;
    logic [8-1:0] phase;
    logic atan_ena;

    always_comb atan_ena = ATAN_EN & (state != state_t_IDLE);

    `ifdef AUTD3_NATIVE_SIM
    BRAM_ATAN_model bram_atan (
        .clka (CLK),
        .ena (atan_ena),
        .addra (atan_key),
        .douta (phase)
    );
    `else
    BRAM_ATAN bram_atan (
        .clka (CLK),
        .ena (atan_ena),
        .addra (atan_key),
        .douta (phase)
    );
    `endif

    always_ff @ (posedge CLK) begin
        sin_01 <= sin[0] + sin[1];
        sin_23 <= sin[2] + sin[3];
        sin_45 <= sin[4] + sin[5];
        sin_67 <= sin[6] + sin[7];
        cos_01 <= cos[0] + cos[1];
        cos_23 <= cos[2] + cos[3];
        cos_45 <= cos[4] + cos[5];
        cos_67 <= cos[6] + cos[7];
        sin_0123 <= sin_01 + sin_23;
        sin_4567 <= sin_45 + sin_67;
        cos_0123 <= cos_01 + cos_23;
        cos_4567 <= cos_45 + cos_67;
        sin_acc <= sin_0123 + sin_4567;
        cos_acc <= cos_0123 + cos_4567;
        atan_key <= {sin_ave[7:1], cos_ave[7:1]};
        phase_out <= phase;
    end
endmodule
