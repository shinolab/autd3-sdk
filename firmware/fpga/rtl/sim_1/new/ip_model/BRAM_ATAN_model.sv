module BRAM_ATAN_model #(
    parameter string MEM_FILE = "rtl/sim_1/new/ip_model/atan.mem"
) (
    input var logic clka,
    input var logic ena,
    input var logic [14-1:0] addra,
    output var logic [8-1:0] douta
);

    logic [8-1:0] mem [16384];

    logic [8-1:0] r;
    logic [8-1:0] q;

    initial begin
        $readmemh(MEM_FILE, mem);
    end

    always_comb douta = q;

    always_ff @ (posedge clka) begin
        if (ena) begin
            r <= mem[addra];
            q <= r;
        end
    end
endmodule
