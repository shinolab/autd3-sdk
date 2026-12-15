module addsub #(
    parameter int unsigned WIDTH = 16
) (
    input var logic CLK,
    input var logic [WIDTH-1:0] A,
    input var logic [WIDTH-1:0] B,
    input var logic ADD,
    output var logic [WIDTH-1:0] S
);
    `ifdef AUTD3_NATIVE_SIM
    ADDSUB_MACRO_model #(
        .WIDTH (WIDTH)
    ) ADDSUB_MACRO_inst (
        .CLK (CLK),
        .A (A),
        .B (B),
        .ADD_SUB (ADD),
        .RESULT (S)
    );
    `else
    ADDSUB_MACRO #(
        .DEVICE ("7SERIES"),
        .LATENCY (2),
        .WIDTH (WIDTH)
    ) ADDSUB_MACRO_inst (
        .CARRYOUT (),
        .RESULT (S),
        .A (A),
        .ADD_SUB (ADD),
        .B (B),
        .CARRYIN (1'b0),
        .CE (1'b1),
        .CLK (CLK),
        .RST (1'b0)
    );
    `endif
endmodule
