module mult #(
    parameter int unsigned WIDTH_A = 16,
    parameter int unsigned WIDTH_B = 16
) (
    input var logic CLK,
    input var logic signed [WIDTH_A-1:0] A,
    input var logic signed [WIDTH_B-1:0] B,
    output var logic signed [(WIDTH_A + WIDTH_B)-1:0] P
);
    `ifdef AUTD3_NATIVE_SIM
    MULT_MACRO_model #(
        .WIDTH_A (WIDTH_A),
        .WIDTH_B (WIDTH_B)
    ) MULT_MACRO_inst (
        .CLK (CLK),
        .A (A),
        .B (B),
        .P (P)
    );
    `else
    MULT_MACRO #(
        .DEVICE ("7SERIES"),
        .LATENCY (3),
        .WIDTH_A (WIDTH_A),
        .WIDTH_B (WIDTH_B)
    ) MULT_MACRO_inst (
        .P (P),
        .A (A),
        .B (B),
        .CE (1'b1),
        .CLK (CLK),
        .RST (1'b0)
    );
    `endif
endmodule
