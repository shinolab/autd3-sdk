module div_16_8_model (
    input var logic [16-1:0] s_axis_dividend_tdata,
    input var logic s_axis_dividend_tvalid,
    input var logic s_axis_dividend_tuser,
    input var logic [8-1:0] s_axis_divisor_tdata,
    input var logic s_axis_divisor_tvalid,
    input var logic aclk,
    output var logic [24-1:0] m_axis_dout_tdata,
    output var logic m_axis_dout_tuser,
    output var logic m_axis_dout_tvalid
);
    logic [4-1:0] divisor;
    logic [16-1:0] quo;
    logic [4-1:0] rem;

    logic valid [8];
    logic user [8];
    logic [24-1:0] data [8];

    always_comb m_axis_dout_tvalid = valid[7];
    always_comb m_axis_dout_tuser = user[7];
    always_comb m_axis_dout_tdata = data[7];

    always_comb divisor = s_axis_divisor_tdata[3:0];

    always_comb begin
        if (divisor == 0) begin
            quo = 16'd0;
            rem = s_axis_dividend_tdata[3:0];
        end else begin
            quo = s_axis_dividend_tdata / divisor;
            rem = 4'((s_axis_dividend_tdata % divisor));
        end
    end

    always_ff @ (posedge aclk) begin
        valid[0] <= s_axis_dividend_tvalid & s_axis_divisor_tvalid;
        user[0] <= s_axis_dividend_tuser;
        data[0] <= {quo, {4{rem[3]}}, rem};
        for (int i = 1; i < 8; i++) begin
            valid[i] <= valid[i - 1];
            user[i] <= user[i - 1];
            data[i] <= data[i - 1];
        end
    end
endmodule
