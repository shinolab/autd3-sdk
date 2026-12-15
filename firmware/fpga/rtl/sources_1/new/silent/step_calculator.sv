module step_calculator #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic DIN_VALID,
    input var logic [16-1:0] COMPLETION_STEPS_INTENSITY,
    input var logic [16-1:0] COMPLETION_STEPS_PHASE,
    input var logic [8-1:0] INTENSITY,
    input var logic [8-1:0] PHASE,
    output var logic [16-1:0] UPDATE_RATE_INTENSITY,
    output var logic [16-1:0] UPDATE_RATE_PHASE,
    output var logic [8-1:0] INTENSITY_OUT,
    output var logic [8-1:0] PHASE_OUT,
    output var logic DOUT_VALID
);
    typedef enum logic [2-1:0] {
        state_t_IDLE,
        state_t_WAIT_CALC,
        state_t_OUTPUT
    } state_t;

    logic [16-1:0] current_target_mem [256];

    logic [8-1:0] diff_mem_i [256];

    logic [8-1:0] diff_mem_p [256];

    logic [16-1:0] step_rem_mem_i [256];

    logic [16-1:0] step_rem_mem_p [256];

    logic dout_valid;

    state_t state;

    logic [8-1:0] output_cnt;
    logic [8-1:0] cnt;
    logic reset_in_i;
    logic reset_in_p;
    logic first_in;
    logic [8-1:0] diff_tmp_i;
    logic [8-1:0] diff_i;
    logic [8-1:0] diff_tmp_p;
    logic [8-1:0] diff_p;
    logic [16-1:0] din_delayed;
    logic [32-1:0] div_out_i;
    logic [32-1:0] div_out_p;
    logic [10-1:0] div_user_i;
    logic [10-1:0] div_user_p;
    logic [8-1:0] intensity_out;
    logic [8-1:0] phase_out;
    logic [16-1:0] update_rate_i;
    logic [16-1:0] update_rate_p;

    initial begin
        for (int i = 0; i < 256; i++) begin
            current_target_mem[i] = 0;
            diff_mem_i[i] = 0;
            diff_mem_p[i] = 0;
            step_rem_mem_i[i] = 0;
            step_rem_mem_p[i] = 0;
        end
        dout_valid = 0;
        state = state_t_IDLE;
    end

    logic [8-1:0] current_i; always_comb current_i = current_target_mem[cnt][15:8];
    logic [8-1:0] current_p; always_comb current_p = current_target_mem[cnt][7:0];
    logic [8-1:0] intensity_din; always_comb intensity_din = din_delayed[15:8];
    logic [8-1:0] phase_din; always_comb phase_din = din_delayed[7:0];
    logic [16-1:0] step_quo_i; always_comb step_quo_i = div_out_i[31:16];
    logic [16-1:0] step_rem_i; always_comb step_rem_i = div_out_i[15:0];
    logic [16-1:0] step_quo_p; always_comb step_quo_p = div_out_p[31:16];
    logic [16-1:0] step_rem_p; always_comb step_rem_p = div_out_p[15:0];
    logic [8-1:0] intensity_q; always_comb intensity_q = div_user_i[9:2];
    logic first_out; always_comb first_out = div_user_i[1];
    logic reset_out_i; always_comb reset_out_i = div_user_i[0];
    logic [8-1:0] phase_q; always_comb phase_q = div_user_p[9:2];
    logic reset_out_p; always_comb reset_out_p = div_user_p[0];
    logic [16-1:0] rem_cur_i; always_comb rem_cur_i = ((reset_out_i) ? ( step_rem_i ) : ( step_rem_mem_i[output_cnt] ));
    logic [16-1:0] rem_cur_p; always_comb rem_cur_p = ((reset_out_p) ? ( step_rem_p ) : ( step_rem_mem_p[output_cnt] ));
    logic rem_left_i; always_comb rem_left_i = rem_cur_i != 0;
    logic rem_left_p; always_comb rem_left_p = rem_cur_p != 0;
    logic [8-1:0] diff_short_p; always_comb diff_short_p = ((diff_tmp_p >= 8'd128) ? (
        9'd256 - diff_tmp_p
    ) : (
        diff_tmp_p
    ));

    always_comb INTENSITY_OUT = intensity_out;
    always_comb PHASE_OUT = phase_out;
    always_comb UPDATE_RATE_INTENSITY = update_rate_i;
    always_comb UPDATE_RATE_PHASE = update_rate_p;
    always_comb DOUT_VALID = dout_valid;

    delay_fifo #(
        .WIDTH (16),
        .DEPTH (2)
    ) delay_fifo_din (
        .CLK (CLK),
        .DIN ({INTENSITY, PHASE}),
        .DOUT (din_delayed)
    );

    `ifdef AUTD3_NATIVE_SIM
    div_16_16_model div_i (
        .aclk (CLK),
        .s_axis_divisor_tvalid (1'b1),
        .s_axis_divisor_tdata (COMPLETION_STEPS_INTENSITY),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser ({intensity_din, first_in, reset_in_i}),
        .s_axis_dividend_tdata ({diff_i, 8'h00}),
        .m_axis_dout_tvalid (),
        .m_axis_dout_tuser (div_user_i),
        .m_axis_dout_tdata (div_out_i)
    );
    `else
    div_16_16 div_i (
        .aclk (CLK),
        .s_axis_divisor_tvalid (1'b1),
        .s_axis_divisor_tdata (COMPLETION_STEPS_INTENSITY),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser ({intensity_din, first_in, reset_in_i}),
        .s_axis_dividend_tdata ({diff_i, 8'h00}),
        .m_axis_dout_tvalid (),
        .m_axis_dout_tuser (div_user_i),
        .m_axis_dout_tdata (div_out_i)
    );
    `endif

    `ifdef AUTD3_NATIVE_SIM
    div_16_16_model div_p (
        .aclk (CLK),
        .s_axis_divisor_tvalid (1'b1),
        .s_axis_divisor_tdata (COMPLETION_STEPS_PHASE),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser ({phase_din, 1'b0, reset_in_p}),
        .s_axis_dividend_tdata ({diff_p, 8'h00}),
        .m_axis_dout_tvalid (),
        .m_axis_dout_tuser (div_user_p),
        .m_axis_dout_tdata (div_out_p)
    );
    `else
    div_16_16 div_p (
        .aclk (CLK),
        .s_axis_divisor_tvalid (1'b1),
        .s_axis_divisor_tdata (COMPLETION_STEPS_PHASE),
        .s_axis_dividend_tvalid (1'b1),
        .s_axis_dividend_tuser ({phase_din, 1'b0, reset_in_p}),
        .s_axis_dividend_tdata ({diff_p, 8'h00}),
        .m_axis_dout_tvalid (),
        .m_axis_dout_tuser (div_user_p),
        .m_axis_dout_tdata (div_out_p)
    );
    `endif

    always @ (posedge CLK) begin
        if (DIN_VALID) begin
            current_target_mem[cnt] <= {INTENSITY, PHASE};
        end
    end

    always @ (posedge CLK) begin
        diff_tmp_i <= ((INTENSITY < current_i) ? ( current_i - INTENSITY ) : ( INTENSITY - current_i ));
        diff_tmp_p <= ((PHASE < current_p) ? ( current_p - PHASE ) : ( PHASE - current_p ));

        first_in <= (state == state_t_IDLE) & DIN_VALID;

        intensity_out <= intensity_q;
        phase_out <= phase_q;

        if (cnt == 0 || cnt == DEPTH + 1 || diff_tmp_i == 0) begin
            reset_in_i <= 1'b0;
            diff_i <= diff_mem_i[cnt];
        end else begin
            reset_in_i <= 1'b1;
            diff_i <= diff_tmp_i;
            diff_mem_i[cnt] <= diff_tmp_i;
        end
        if (cnt == 0 || cnt == DEPTH + 1 || diff_tmp_p == 0) begin
            reset_in_p <= 1'b0;
            diff_p <= diff_mem_p[cnt];
        end else begin
            reset_in_p <= 1'b1;
            diff_p <= diff_short_p;
            diff_mem_p[cnt] <= diff_short_p;
        end

        update_rate_i <= step_quo_i + {15'd0, rem_left_i};
        update_rate_p <= step_quo_p + {15'd0, rem_left_p};
        if (state == state_t_OUTPUT) begin
            step_rem_mem_i[output_cnt] <= rem_cur_i - {15'd0, rem_left_i};
            step_rem_mem_p[output_cnt] <= rem_cur_p - {15'd0, rem_left_p};
        end
    end

    always @ (posedge CLK) begin
        case (state)
            state_t_IDLE: begin
                dout_valid <= 1'b0;
                output_cnt <= 0;
                if (DIN_VALID) begin
                    cnt <= 1;
                    state <= state_t_WAIT_CALC;
                end else begin
                    cnt <= 0;
                end
            end
            state_t_WAIT_CALC: begin
                cnt <= cnt + 1;
                if (first_out) begin
                    state <= state_t_OUTPUT;
                end
            end
            state_t_OUTPUT: begin
                cnt <= ((cnt == DEPTH + 1) ? ( cnt ) : ( cnt + 1 ));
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
endmodule
