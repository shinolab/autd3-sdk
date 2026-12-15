module MULT_MACRO_model #(
    parameter int unsigned WIDTH_A = 16,
    parameter int unsigned WIDTH_B = 16
) (
    input var logic CLK,
    input var logic signed [WIDTH_A-1:0] A,
    input var logic signed [WIDTH_B-1:0] B,
    output var logic signed [(WIDTH_A + WIDTH_B)-1:0] P
);
    logic signed [(WIDTH_A + WIDTH_B)-1:0] p [3];

    always_comb P = p[2];

    always_ff @ (posedge CLK) begin
        p[0] <= A * B;
        for (int i = 1; i < 3; i++) begin
            p[i] <= p[i - 1];
        end
    end
endmodule
