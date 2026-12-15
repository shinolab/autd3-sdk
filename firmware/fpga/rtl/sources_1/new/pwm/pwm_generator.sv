module pwm_generator (
    input var logic CLK,
    input var logic [9-1:0] TIME_CNT,
    input var logic [9-1:0] RISE,
    input var logic [9-1:0] FALL,
    output var logic PWM_OUT
);
    always_ff @ (posedge CLK) begin
        if (RISE <= FALL) begin
            PWM_OUT <= (RISE <= TIME_CNT) & (TIME_CNT < FALL);
        end else begin
            PWM_OUT <= (TIME_CNT < FALL) | (RISE <= TIME_CNT);
        end
    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_pwm_generator__
    `ifdef __veryl_wavedump_autd3_fpga_test_pwm_generator__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_pwm_generator.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
