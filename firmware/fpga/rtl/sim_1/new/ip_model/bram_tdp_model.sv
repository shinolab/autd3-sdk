module bram_tdp_model #(
    parameter int unsigned ADDR_A = 8,
    parameter int unsigned WIDTH_B = 16,
    parameter int unsigned ADDR_B = 8,
    parameter bit REG_A = 0,
    parameter logic [16-1:0] INIT = 0,
    parameter string MEM_FILE = ""
) (
    input var logic clka,
    input var logic ena,
    input var logic wea,
    input var logic [ADDR_A-1:0] addra,
    input var logic [16-1:0] dina,
    output var logic [16-1:0] douta,
    input var logic clkb,
    input var logic enb,
    input var logic web,
    input var logic [ADDR_B-1:0] addrb,
    input var logic [WIDTH_B-1:0] dinb,
    output var logic [WIDTH_B-1:0] doutb
);
    localparam int unsigned DEPTH_A = 1 << ADDR_A;
    localparam int unsigned R = ((WIDTH_B > 16) ? ( WIDTH_B / 16 ) : ( 1 ));

    logic [16-1:0] mem [DEPTH_A];

    int unsigned depth;

    logic [16-1:0] ra;

    logic [16-1:0] qa;

    logic [WIDTH_B-1:0] rb;

    logic [WIDTH_B-1:0] qb;

    initial begin
        ra = '0;
        qa = '0;
        rb = '0;
        qb = '0;
        depth = DEPTH_A;
        for (int i = 0; i < depth; i++) begin
            mem[i] = INIT;
        end
        if (MEM_FILE != "") begin
            $readmemh(MEM_FILE, mem);
        end
    end

    always_comb douta = ((REG_A) ? ( qa ) : ( ra ));
    always_comb doutb = qb;

    always @ (posedge clka) begin
        if (ena) begin
            if (wea) begin
                mem[addra] <= dina;
                ra <= dina;
            end else begin
                ra <= mem[addra];
            end
            qa <= ra;
        end
    end

    if (WIDTH_B == 8) begin :g_byte
        always @ (posedge clkb) begin
            if (enb) begin
                if (web) begin
                    if (addrb[0]) begin
                        mem[addrb[ADDR_B - 1:1]][15:8] <= dinb;
                    end else begin
                        mem[addrb[ADDR_B - 1:1]][7:0] <= dinb;
                    end
                    rb <= dinb;
                end else begin
                    rb <= ((addrb[0]) ? ( mem[addrb[ADDR_B - 1:1]][15:8] ) : ( mem[addrb[ADDR_B - 1:1]][7:0] ));
                end
                qb <= rb;
            end
        end
    end else begin :g_word
        always @ (posedge clkb) begin
            if (enb) begin
                for (int k = 0; k < R; k++) begin
                    if (web) begin
                        mem[addrb * R + k] <= dinb[k*(16)+:(16)];
                        rb[k*(16)+:(16)] <= dinb[k*(16)+:(16)];
                    end else begin
                        rb[k*(16)+:(16)] <= mem[addrb * R + k];
                    end
                end
                qb <= rb;
            end
        end
    end

endmodule
