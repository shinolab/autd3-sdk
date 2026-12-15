module sqrt_36_model (
    input var logic aclk,
    input var logic s_axis_cartesian_tvalid,
    input var logic s_axis_cartesian_tuser,
    input var logic [40-1:0] s_axis_cartesian_tdata,
    output var logic m_axis_dout_tvalid,
    output var logic m_axis_dout_tuser,
    output var logic [24-1:0] m_axis_dout_tdata
);
    logic valid [10];
    logic user [10];
    logic [24-1:0] data [10];

    always_comb m_axis_dout_tvalid = valid[9];
    always_comb m_axis_dout_tuser = user[9];
    always_comb m_axis_dout_tdata = data[9];

    always_ff @ (posedge aclk) begin
        valid[0] <= s_axis_cartesian_tvalid;
        user[0] <= s_axis_cartesian_tuser;
        data[0] <= {5'd0, isqrt(s_axis_cartesian_tdata[35:0])};
        for (int i = 1; i < 10; i++) begin
            valid[i] <= valid[i - 1];
            user[i] <= user[i - 1];
            data[i] <= data[i - 1];
        end
    end

    function automatic logic [19-1:0] isqrt(
        input var logic [36-1:0] x
    ) ;
        logic [19-1:0] r;
        logic [19-1:0] t;
        logic [38-1:0] sq;
        r = 19'd0;
        for (int i = 18 - 1; i >= 0; i--) begin
            t = r;
            t[i] = 1'b1;
            sq = t * t;
            if (sq <= {2'd0, x}) begin
                r = t;
            end
        end
        return r;
    endfunction
endmodule
