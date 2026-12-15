module div_32_16_model (
    input var logic [32-1:0] s_axis_dividend_tdata,
    input var logic s_axis_dividend_tvalid,
    input var logic s_axis_dividend_tuser,
    input var logic [16-1:0] s_axis_divisor_tdata,
    input var logic s_axis_divisor_tvalid,
    input var logic aclk,
    output var logic [48-1:0] m_axis_dout_tdata,
    output var logic m_axis_dout_tuser,
    output var logic m_axis_dout_tvalid
);
    logic valid [34];
    logic user [34];
    logic [48-1:0] data [34];

    always_comb m_axis_dout_tvalid = valid[33];
    always_comb m_axis_dout_tuser = user[33];
    always_comb m_axis_dout_tdata = data[33];

    always_ff @ (posedge aclk) begin
        valid[0] <= s_axis_dividend_tvalid & s_axis_divisor_tvalid;
        user[0] <= s_axis_dividend_tuser;
        if (s_axis_divisor_tdata == 0) begin
            data[0] <= {16'hFFFF, ~s_axis_dividend_tdata[31:16], s_axis_dividend_tdata[15:0]};
        end else begin
            data[0] <= {
                s_axis_dividend_tdata / s_axis_divisor_tdata, 16'((s_axis_dividend_tdata % s_axis_divisor_tdata))
            };
        end
        for (int i = 1; i < 34; i++) begin
            valid[i] <= valid[i - 1];
            user[i] <= user[i - 1];
            data[i] <= data[i - 1];
        end
    end
endmodule
