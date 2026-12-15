module delay_fifo #(
    parameter int unsigned WIDTH = 8,
    parameter int unsigned DEPTH = 16
) (
    input var logic CLK,
    input var logic [WIDTH-1:0] DIN,
    output var logic [WIDTH-1:0] DOUT
);
    logic [WIDTH-1:0] buffer [DEPTH];

    always_comb DOUT = buffer[DEPTH - 1];

    always_ff @ (posedge CLK) begin
        buffer[0] <= DIN;
        for (int i = 1; i < DEPTH; i++) begin
            buffer[i] <= buffer[i - 1];
        end
    end
endmodule
