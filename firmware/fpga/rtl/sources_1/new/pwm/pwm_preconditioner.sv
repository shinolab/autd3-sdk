module pwm_preconditioner #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic DIN_VALID,
    input var logic [9-1:0] PULSE_WIDTH,
    input var logic [8-1:0] PHASE,
    output var logic [9-1:0] RISE [DEPTH],
    output var logic [9-1:0] FALL [DEPTH],
    output var logic DOUT_VALID
);
    typedef enum logic [2-1:0] {
        state_t_IDLE,
        state_t_RUN,
        state_t_DONE
    } state_t;

    logic [9-1:0] s_rise;
    logic [9-1:0] s_fall;
    logic [$clog2(DEPTH + 1)-1:0] cnt;

    state_t state;

    initial begin
        state = state_t_IDLE;
    end

    always_ff @ (posedge CLK) begin
        s_rise <= {1'b1, PHASE, 1'b0} - {2'b00, PULSE_WIDTH[8:1]};
        s_fall <= {1'b0, PHASE, 1'b0} + {2'b00, PULSE_WIDTH[8:1]} + PULSE_WIDTH[0];
    end

    always @ (posedge CLK) begin
        case (state)
            state_t_IDLE: begin
                DOUT_VALID <= 1'b0;
                cnt <= 0;
                state <= ((DIN_VALID) ? ( state_t_RUN ) : ( state ));
            end
            state_t_RUN: begin
                cnt <= cnt + 1;
                RISE[cnt] <= s_rise;
                FALL[cnt] <= s_fall;
                state <= ((cnt == DEPTH - 1) ? ( state_t_DONE ) : ( state ));
            end
            state_t_DONE: begin
                DOUT_VALID <= 1'b1;
                state <= state_t_IDLE;
            end
            default: begin
                state <= state_t_IDLE;
            end
        endcase
    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_pwm_preconditioner__
    `ifdef __veryl_wavedump_autd3_fpga_test_pwm_preconditioner__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_pwm_preconditioner.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
