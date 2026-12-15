module flash_host (
    input var logic BUS_CLK,
    input var logic CLK,
    input var logic REG_EN,
    input var logic BUF_EN,
    input var logic WE,
    input var logic [9-1:0] ADDR,
    input var logic [16-1:0] DATA_IN,
    output var logic [16-1:0] DATA_OUT,
    flash_bus_if.host_port FLASH_BUS
);
    localparam int unsigned BufWords = params::FlashBufBytes / 2;

    logic [8-1:0] op_reg;

    logic [24-1:0] addr_reg;

    logic [24-1:0] len_reg;

    logic req;

    logic [16-1:0] rdata;

    logic ack;
    logic ack_sync;
    logic busy;

    logic [16-1:0] buf_word;

    logic buf_msb;

    logic pending;

    logic [8-1:0] cmd_op;

    logic [24-1:0] cmd_addr;

    logic [24-1:0] cmd_len;

    initial begin
        op_reg = 8'd0;
        addr_reg = 24'd0;
        len_reg = 24'd0;
        req = 1'b0;
        rdata = 16'd0;
        ack = 1'b0;
        buf_word = 16'd0;
        buf_msb = 1'b0;
        pending = 1'b0;
        cmd_op = 8'd0;
        cmd_addr = 24'd0;
        cmd_len = 24'd0;
    end

    cdc_sync ack_cdc (
        .CLK (BUS_CLK),
        .D (ack),
        .Q (ack_sync)
    );

    always_comb busy = req != ack_sync;
    always_comb DATA_OUT = rdata;

    always @ (posedge BUS_CLK) begin
        if (WE & REG_EN) begin
            case (ADDR[7:0])
                params::ADDR_FLASH_CMD: begin
                    if (!busy) begin
                        op_reg <= DATA_IN[7:0];
                        req <= ~req;
                    end
                end
                params::ADDR_FLASH_ADDR_0: addr_reg[15:0] <= DATA_IN;
                params::ADDR_FLASH_ADDR_1: addr_reg[23:16] <= DATA_IN[7:0];
                params::ADDR_FLASH_LEN_0: len_reg[15:0] <= DATA_IN;
                params::ADDR_FLASH_LEN_1: len_reg[23:16] <= DATA_IN[7:0];
                default: begin
                end
            endcase
        end
        if (REG_EN) begin
            case (ADDR[7:0])
                params::ADDR_FLASH_CMD: rdata <= {8'd0, op_reg};
                params::ADDR_FLASH_ADDR_0: rdata <= addr_reg[15:0];
                params::ADDR_FLASH_ADDR_1: rdata <= {8'd0, addr_reg[23:16]};
                params::ADDR_FLASH_LEN_0: rdata <= len_reg[15:0];
                params::ADDR_FLASH_LEN_1: rdata <= {8'd0, len_reg[23:16]};
                params::ADDR_FLASH_STATUS: rdata <= {FLASH_BUS.ERR, 7'd0, busy};
                params::ADDR_FLASH_RESULT_0: rdata <= FLASH_BUS.RESULT[15:0];
                params::ADDR_FLASH_RESULT_1: rdata <= FLASH_BUS.RESULT[31:16];
                params::ADDR_FLASH_USR_ACCESS_0: rdata <= FLASH_BUS.USR_ACCESS[15:0];
                params::ADDR_FLASH_USR_ACCESS_1: rdata <= FLASH_BUS.USR_ACCESS[31:16];
                default: rdata <= 16'd0;
            endcase
        end
    end

    (* ram_style = "block" *)
    logic [16-1:0] buf_mem [BufWords];

    always_ff @ (posedge BUS_CLK) begin
        if (BUF_EN & WE) begin
            buf_mem[ADDR] <= DATA_IN;
        end
    end

    always @ (posedge CLK) begin
        buf_word <= buf_mem[FLASH_BUS.BUF_IDX[9:1]];
        buf_msb <= FLASH_BUS.BUF_IDX[0];
    end

    always_comb FLASH_BUS.BUF_BYTE = ((buf_msb) ? ( buf_word[15:8] ) : ( buf_word[7:0] ));

    logic requested;

    always_comb FLASH_BUS.CMD_VALID = pending;
    always_comb FLASH_BUS.CMD_OP = cmd_op;
    always_comb FLASH_BUS.CMD_ADDR = cmd_addr;
    always_comb FLASH_BUS.CMD_LEN = cmd_len;

    cdc_toggle req_cdc (
        .CLK (CLK),
        .TOGGLE (req),
        .PULSE (requested)
    );

    always @ (posedge CLK) begin
        if (requested) begin
            pending <= 1'b1;
            cmd_op <= op_reg;
            cmd_addr <= addr_reg;
            cmd_len <= len_reg;
        end else if (FLASH_BUS.CMD_ACCEPT) begin
            pending <= 1'b0;
        end
        if (FLASH_BUS.DONE) begin
            ack <= ~ack;
        end
    end

endmodule
