module mult_8x8_model (
    input var logic CLK,
    input var logic [8-1:0] A,
    input var logic [8-1:0] B,
    output var logic [16-1:0] P
);
    logic [16-1:0] p [3];

    always_comb P = p[2];

    always_ff @ (posedge CLK) begin
        p[0] <= A * B;
        for (int i = 1; i < 3; i++) begin
            p[i] <= p[i - 1];
        end
    end
endmodule
