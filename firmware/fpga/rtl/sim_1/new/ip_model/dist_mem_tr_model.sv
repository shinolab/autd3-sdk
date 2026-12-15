module dist_mem_tr_model #(
    parameter string MEM_FILE = "rtl/sim_1/new/ip_model/tr.mem"
) (
    input var logic [8-1:0] a,
    output var logic [32-1:0] spo
);

    logic [32-1:0] mem [256];

    initial begin
        $readmemh(MEM_FILE, mem);
    end

    always_comb spo = mem[a];
endmodule
