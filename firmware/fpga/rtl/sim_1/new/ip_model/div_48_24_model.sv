module div_48_24_model (
    input var logic [48-1:0] s_axis_dividend_tdata,
    input var logic s_axis_dividend_tvalid,
    input var logic s_axis_dividend_tuser,
    output var logic s_axis_dividend_tready,
    input var logic [24-1:0] s_axis_divisor_tdata,
    input var logic s_axis_divisor_tvalid,
    output var logic s_axis_divisor_tready,
    input var logic aclk,
    output var logic [72-1:0] m_axis_dout_tdata,
    output var logic m_axis_dout_tuser,
    output var logic m_axis_dout_tvalid
);

    logic [3-1:0] phase;

    logic ready;

    logic valid [51];
    logic user [51];
    logic [72-1:0] data [51];

    initial begin
        phase = 3'd0;
        ready = 1'b0;
    end

    always_comb s_axis_dividend_tready = ready;
    always_comb s_axis_divisor_tready = ready;
    always_comb m_axis_dout_tvalid = valid[50];
    always_comb m_axis_dout_tuser = user[50];
    always_comb m_axis_dout_tdata = data[50];

    always @ (posedge aclk) begin
        phase <= phase + 1;
        ready <= phase == 3'd7;
        valid[0] <= s_axis_dividend_tvalid & s_axis_divisor_tvalid & ready;
        user[0] <= s_axis_dividend_tuser;
        if (s_axis_divisor_tdata == 0) begin
            data[0] <= {24'hFFFFFF, ~s_axis_dividend_tdata[47:24], s_axis_dividend_tdata[23:0]};
        end else begin
            data[0] <= {
                s_axis_dividend_tdata / s_axis_divisor_tdata, 24'((s_axis_dividend_tdata % s_axis_divisor_tdata))
            };
        end
        for (int i = 1; i < 51; i++) begin
            valid[i] <= valid[i - 1];
            user[i] <= user[i - 1];
            data[i] <= data[i - 1];
        end
    end
endmodule
