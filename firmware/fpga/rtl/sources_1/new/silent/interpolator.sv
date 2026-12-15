module interpolator #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic DIN_VALID,
    input var logic [16-1:0] UPDATE_RATE_INTENSITY,
    input var logic [16-1:0] UPDATE_RATE_PHASE,
    input var logic [8-1:0] INTENSITY_IN,
    input var logic [8-1:0] PHASE_IN,
    output var logic [8-1:0] INTENSITY_OUT,
    output var logic [8-1:0] PHASE_OUT,
    output var logic DOUT_VALID
);
    typedef enum logic [2-1:0] {
        state_t_IDLE,
        state_t_WAIT,
        state_t_RUN
    } state_t;

    logic [32-1:0] current_mem [256];

    logic dout_valid;

    state_t state;

    logic [32-1:0] current_0;
    logic [32-1:0] current_1;
    logic [16-1:0] update_rate_i;
    logic [16-1:0] update_rate_p;
    logic signed [17-1:0] update_rate_i_p;
    logic signed [17-1:0] update_rate_i_n;
    logic signed [17-1:0] update_rate_p_p;
    logic signed [17-1:0] update_rate_p_n;
    logic signed [17-1:0] step_i;
    logic signed [17-1:0] step_i_buf;
    logic signed [17-1:0] step_p;
    logic signed [17-1:0] step_p_wrapped;
    logic [8-1:0] cnt;
    logic [16-1:0] intensity_out;
    logic [16-1:0] phase_out;

    initial begin
        for (int i = 0; i < 256; i++) begin
            current_mem[i] = 0;
        end
        dout_valid = 0;
        state = state_t_IDLE;
    end

    always_comb INTENSITY_OUT = intensity_out[15:8];
    always_comb PHASE_OUT = phase_out[15:8];
    always_comb DOUT_VALID = dout_valid;

    function automatic logic signed [17-1:0] clamp(
        input var logic signed [17-1:0] value,
        input var logic signed [17-1:0] lower,
        input var logic signed [17-1:0] upper
    ) ;
        if (value < 17'sd0) begin
            return ((lower < value) ? ( value ) : ( lower ));
        end else begin
            return ((value < upper) ? ( value ) : ( upper ));
        end
    endfunction

    always_ff @ (posedge CLK) begin
        step_i <= $signed({1'b0, INTENSITY_IN, 8'h00}) - $signed({1'b0, current_mem[cnt][31:16]});
        step_p <= $signed({1'b0, PHASE_IN, 8'h00}) - $signed({1'b0, current_mem[cnt][15:0]});
        current_0 <= current_mem[cnt];
        update_rate_i <= UPDATE_RATE_INTENSITY;
        update_rate_p <= UPDATE_RATE_PHASE;

        step_i_buf <= step_i;
        if (step_p < 17'sd0) begin
            if (-17'sd32768 <= step_p) begin
                step_p_wrapped <= step_p;
            end else begin
                step_p_wrapped <= {1'b1, step_p} + 18'sd65536;
            end
        end else begin
            if (step_p <= 17'sd32768) begin
                step_p_wrapped <= step_p;
            end else begin
                step_p_wrapped <= {1'b0, step_p} - 18'sd65536;
            end
        end
        current_1 <= current_0;
        update_rate_i_p <= $signed({1'b0, update_rate_i});
        update_rate_i_n <= -$signed({1'b0, update_rate_i});
        update_rate_p_p <= $signed({1'b0, update_rate_p});
        update_rate_p_n <= -$signed({1'b0, update_rate_p});

        intensity_out <= $signed({1'b0, current_1[31:16]}) + clamp(step_i_buf, update_rate_i_n, update_rate_i_p);
        phase_out <= $signed({1'b0, current_1[15:0]}) + clamp(step_p_wrapped, update_rate_p_n, update_rate_p_p);
    end

    always @ (posedge CLK) begin
        case (state)
            state_t_IDLE: begin
                dout_valid <= 1'b0;
                if (DIN_VALID) begin
                    state <= state_t_WAIT;
                    cnt <= 1;
                end else begin
                    cnt <= 0;
                end
            end
            state_t_WAIT: begin
                cnt <= cnt + 1;
                state <= state_t_RUN;
            end
            state_t_RUN: begin
                cnt <= cnt + 1;
                dout_valid <= 1'b1;
                state <= ((cnt == DEPTH + 1) ? ( state_t_IDLE ) : ( state ));
            end
            default: begin
                state <= state_t_IDLE;
            end
        endcase
    end

    always @ (posedge CLK) begin
        if (dout_valid) begin
            current_mem[cnt - 3] <= {intensity_out, phase_out};
        end
    end
endmodule
