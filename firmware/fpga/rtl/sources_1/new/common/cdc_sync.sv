module cdc_sync #(
    parameter int WIDTH = 1
) (
    input var logic CLK,
    input var logic [WIDTH-1:0] D,
    output var logic [WIDTH-1:0] Q
);
    (* ASYNC_REG = "TRUE" *)

    logic [WIDTH-1:0] meta;
    (* ASYNC_REG = "TRUE" *)

    logic [WIDTH-1:0] sync;

    initial begin
        meta = '0;
        sync = '0;
    end

    always_comb Q = sync;

    always @ (posedge CLK) begin
        meta <= D;
        sync <= meta;
    end
endmodule
