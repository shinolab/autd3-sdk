module time_cnt_generator (
    input var logic CLK,
    input var logic [57-1:0] SYS_TIME,
    input var logic SKIP_ONE_ASSERT,
    output var logic [9-1:0] TIME_CNT,
    output var logic UPDATE
);

    logic [9-1:0] t_prev;

    initial begin
        t_prev = '0;
    end

    logic cross0; always_comb cross0 = (SYS_TIME[8:0] == 9'd0) & (t_prev != 9'd0);
    logic cross0_with_skip; always_comb cross0_with_skip = (SYS_TIME[8:0] == 9'd1) & SKIP_ONE_ASSERT;

    always @ (posedge CLK) begin
        t_prev <= SYS_TIME[8:0];
        TIME_CNT <= t_prev;
        UPDATE <= cross0 | cross0_with_skip;
    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_time_cnt_generator__
    `ifdef __veryl_wavedump_autd3_fpga_test_time_cnt_generator__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_time_cnt_generator.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
