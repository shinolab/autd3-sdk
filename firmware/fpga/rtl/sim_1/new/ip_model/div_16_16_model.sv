module div_16_16_model (
    input var logic aclk,
    input var logic s_axis_divisor_tvalid,
    input var logic [16-1:0] s_axis_divisor_tdata,
    input var logic s_axis_dividend_tvalid,
    input var logic [10-1:0] s_axis_dividend_tuser,
    input var logic [16-1:0] s_axis_dividend_tdata,
    output var logic m_axis_dout_tvalid,
    output var logic [10-1:0] m_axis_dout_tuser,
    output var logic [32-1:0] m_axis_dout_tdata
);
    logic valid [18];
    logic [10-1:0] user [18];
    logic [32-1:0] data [18];

    always_comb m_axis_dout_tvalid = valid[17];
    always_comb m_axis_dout_tuser = user[17];
    always_comb m_axis_dout_tdata = data[17];

    always_ff @ (posedge aclk) begin
        valid[0] <= s_axis_dividend_tvalid & s_axis_divisor_tvalid;
        user[0] <= s_axis_dividend_tuser;
        if (s_axis_divisor_tdata == 0) begin
            data[0] <= {16'hFFFF, s_axis_dividend_tdata};
        end else begin
            data[0] <= {s_axis_dividend_tdata / s_axis_divisor_tdata, s_axis_dividend_tdata % s_axis_divisor_tdata};
        end
        for (int i = 1; i < 18; i++) begin
            valid[i] <= valid[i - 1];
            user[i] <= user[i - 1];
            data[i] <= data[i - 1];
        end
    end
endmodule
