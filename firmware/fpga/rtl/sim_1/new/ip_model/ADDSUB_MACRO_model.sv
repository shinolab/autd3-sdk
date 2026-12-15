module ADDSUB_MACRO_model #(
    parameter int unsigned WIDTH = 16
) (
    input var logic CLK,
    input var logic [WIDTH-1:0] A,
    input var logic [WIDTH-1:0] B,
    input var logic ADD_SUB,
    output var logic [WIDTH-1:0] RESULT
);
    logic [WIDTH-1:0] a;
    logic [WIDTH-1:0] b;
    logic add;
    logic [WIDTH-1:0] s;

    always_comb RESULT = s;

    always_ff @ (posedge CLK) begin
        a <= A;
        b <= B;
        add <= ADD_SUB;
        s <= ((add) ? ( a + b ) : ( a - b ));
    end
endmodule
