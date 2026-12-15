module pwm #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic [9-1:0] TIME_CNT,
    input var logic UPDATE,
    input var logic DIN_VALID,
    input var logic [9-1:0] PULSE_WIDTH,
    input var logic [8-1:0] PHASE,
    output var logic PWM_OUT [DEPTH]
);
    logic [9-1:0] R [DEPTH];
    logic [9-1:0] F [DEPTH];

    pwm_preconditioner #(
        .DEPTH (DEPTH)
    ) pwm_preconditioner_0 (
        .CLK (CLK),
        .DIN_VALID (DIN_VALID),
        .PULSE_WIDTH (PULSE_WIDTH),
        .PHASE (PHASE),
        .RISE (R),
        .FALL (F),
        .DOUT_VALID ()
    );

    for (genvar i = 0; i < DEPTH; i++) begin :gen_pwm
        logic [9-1:0] R_buf;
        logic [9-1:0] F_buf;
        always_ff @ (posedge CLK) begin
            if (UPDATE) begin
                R_buf <= R[i];
                F_buf <= F[i];
            end
        end
        pwm_generator pwm_generator_0 (
            .CLK (CLK),
            .TIME_CNT (TIME_CNT),
            .RISE (R_buf),
            .FALL (F_buf),
            .PWM_OUT (PWM_OUT[i])
        );
    end
endmodule
