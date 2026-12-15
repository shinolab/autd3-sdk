module sin_table_model #(
    parameter string MEM_FILE = "rtl/sim_1/new/ip_model/sin.mem"
) (
    input var logic [8-1:0] a,
    input var logic [8-1:0] dpra,
    output var logic [8-1:0] spo,
    output var logic [8-1:0] dpo
);

    logic [8-1:0] mem [256];

    initial begin
        $readmemh(MEM_FILE, mem);
    end

    always_comb spo = mem[a];
    always_comb dpo = mem[dpra];
endmodule
