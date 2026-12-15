module flash_spi #(
    parameter int unsigned POLL_INTERVAL = 20480,
    parameter int unsigned POLL_LIMIT = 5000
) (
    input var logic CLK,
    input var logic START,
    input var logic CMD_VALID,
    output var logic CMD_ACCEPT,
    input var logic [8-1:0] CMD_OP,
    input var logic [24-1:0] CMD_ADDR,
    input var logic [24-1:0] CMD_LEN,
    output var logic [10-1:0] BUF_IDX,
    input var logic [8-1:0] BUF_BYTE,
    output var logic DONE,
    output var logic [8-1:0] ERR,
    output var logic [32-1:0] RESULT,
    output var logic REBOOT,
    output var logic SCK,
    output var logic CS_N,
    output var logic MOSI,
    input var logic MISO
);
    localparam logic [8-1:0] SPI_RDSR = 8'h05;
    localparam logic [8-1:0] SPI_READ = 8'h03;
    localparam logic [8-1:0] SPI_WREN = 8'h06;
    localparam logic [8-1:0] SPI_SE = 8'hD8;
    localparam logic [8-1:0] SPI_PP = 8'h02;

    localparam logic [25-1:0] SectorBytes = 25'h10000;
    localparam int unsigned StartupBits = 8;

    typedef enum logic [5-1:0] {
        state_t_WAIT_START,
        state_t_STARTUP,
        state_t_IDLE,
        state_t_SELECT,
        state_t_SEND,
        state_t_RECV,
        state_t_WRITE,
        state_t_DESELECT,
        state_t_ERASE_WREN,
        state_t_ERASE_CMD,
        state_t_PROGRAM_WREN,
        state_t_PROGRAM_CMD,
        state_t_POLL,
        state_t_POLL_CHECK,
        state_t_POLL_WAIT,
        state_t_NEXT,
        state_t_FINISH
    } state_t;

    state_t state;

    state_t ret;

    logic [2-1:0] div;

    logic [6-1:0] bit_cnt;

    logic [6-1:0] tx_bits;

    logic [32-1:0] tx;

    logic [8-1:0] rx;

    logic [24-1:0] rx_left;

    logic [9-1:0] wr_left;

    logic [8-1:0] wr_byte;

    logic [10-1:0] buf_idx;

    logic [24-1:0] addr_cur;

    logic [24-1:0] len_left;

    logic [9-1:0] sectors_left;

    logic [16-1:0] polls;

    logic [16-1:0] wait_cnt;

    logic [8-1:0] op;

    logic [8-1:0] err;

    logic [32-1:0] crc;

    logic [24-1:0] received;

    logic [32-1:0] result;

    logic miso_q;

    logic accept;

    logic done;

    logic reboot;

    logic sck;

    logic cs_n;

    logic mosi;

    initial begin
        state = state_t_WAIT_START;
        ret = state_t_IDLE;
        div = 2'd0;
        bit_cnt = 6'd0;
        tx_bits = 6'd0;
        tx = 32'd0;
        rx = 8'd0;
        rx_left = 24'd0;
        wr_left = 9'd0;
        wr_byte = 8'd0;
        buf_idx = 10'd0;
        addr_cur = 24'd0;
        len_left = 24'd0;
        sectors_left = 9'd0;
        polls = 16'd0;
        wait_cnt = 16'd0;
        op = 8'd0;
        err = params::FLASH_ERR_NONE;
        crc = 32'hFFFFFFFF;
        received = 24'd0;
        result = 32'd0;
        miso_q = 1'b0;
        accept = 1'b0;
        done = 1'b0;
        reboot = 1'b0;
        sck = 1'b0;
        cs_n = 1'b1;
        mosi = 1'b0;
    end

    logic [25-1:0] cmd_end;
    logic [25-1:0] erase_span;
    logic cmd_in_flash;
    logic cmd_writable;
    logic [9-1:0] page_room;
    logic [9-1:0] page_bytes;
    logic erase_target_ok;
    logic program_target_ok;

    always_comb CMD_ACCEPT = accept;
    always_comb BUF_IDX = buf_idx;
    always_comb DONE = done;
    always_comb ERR = err;
    always_comb RESULT = result;
    always_comb REBOOT = reboot;
    always_comb SCK = sck;
    always_comb CS_N = cs_n;
    always_comb MOSI = mosi;

    function automatic logic [32-1:0] crc32_update(
        input var logic [32-1:0] c,
        input var logic [8-1:0] d
    ) ;
        logic [32-1:0] x;
        x = c ^ {24'd0, d};
        for (int _i = 0; _i < 8; _i++) begin
            x = ((x[0]) ? ( ({1'b0, x[31:1]} ^ 32'hEDB88320) ) : ( {1'b0, x[31:1]} ));
        end
        return x;
    endfunction

    always_comb cmd_end = {1'b0, CMD_ADDR} + {1'b0, CMD_LEN};
    always_comb erase_span = {9'd0, CMD_ADDR[15:0]} + {1'b0, CMD_LEN} + 25'hFFFF;
    always_comb cmd_in_flash = cmd_end <= params::FlashEnd;
    always_comb cmd_writable = (CMD_ADDR >= params::FlashWritableBase) && cmd_in_flash;
    always_comb page_room = 9'h100 - {1'b0, addr_cur[7:0]};
    always_comb page_bytes = ((len_left > {15'd0, page_room}) ? ( page_room ) : ( len_left[8:0] ));
    always_comb erase_target_ok = (addr_cur >= params::FlashWritableBase)
        && (({1'b0, addr_cur} + SectorBytes) <= params::FlashEnd);
    always_comb program_target_ok = (addr_cur >= params::FlashWritableBase)
        && (({1'b0, addr_cur} + {16'd0, page_bytes}) <= params::FlashEnd);

    always @ (posedge CLK) begin
        miso_q <= MISO;
        accept <= 1'b0;
        done <= 1'b0;
        reboot <= 1'b0;
        case (state)
            state_t_WAIT_START: begin
                if (START) begin
                    div <= 2'd0;
                    bit_cnt <= 6'd0;
                    state <= state_t_STARTUP;
                end
            end
            state_t_STARTUP: begin
                div <= div + 2'd1;
                sck <= (div == 2'd1) || (div == 2'd2);
                if (div == 2'd3) begin
                    bit_cnt <= bit_cnt + 6'd1;
                    if (bit_cnt == 6'((StartupBits - 1))) begin
                        state <= state_t_IDLE;
                    end
                end
            end
            state_t_IDLE: begin
                sck <= 1'b0;
                div <= 2'd0;
                bit_cnt <= 6'd0;
                if (CMD_VALID) begin
                    accept <= 1'b1;
                    op <= CMD_OP;
                    crc <= 32'hFFFFFFFF;
                    received <= 24'd0;
                    err <= params::FLASH_ERR_NONE;
                    polls <= 16'd0;
                    rx_left <= 24'd0;
                    wr_left <= 9'd0;
                    buf_idx <= 10'd0;
                    ret <= state_t_FINISH;
                    state <= state_t_FINISH;
                    case (CMD_OP)
                        params::FLASH_OP_CRC32: begin
                            tx <= {SPI_READ, CMD_ADDR};
                            tx_bits <= 6'd32;
                            rx_left <= CMD_LEN;
                            if (!cmd_in_flash) begin
                                err <= params::FLASH_ERR_INVALID;
                            end else if (CMD_LEN != 24'd0) begin
                                state <= state_t_SELECT;
                            end
                        end
                        params::FLASH_OP_ERASE: begin
                            addr_cur <= {CMD_ADDR[23:16], 16'h0000};
                            sectors_left <= erase_span[24:16];
                            if (!cmd_writable) begin
                                err <= params::FLASH_ERR_PROTECTED;
                            end else if (CMD_LEN != 24'd0) begin
                                state <= state_t_ERASE_WREN;
                            end
                        end
                        params::FLASH_OP_PROGRAM: begin
                            addr_cur <= CMD_ADDR;
                            len_left <= CMD_LEN;
                            if (CMD_LEN > 24'(params::FlashBufBytes)) begin
                                err <= params::FLASH_ERR_INVALID;
                            end else if (!cmd_writable) begin
                                err <= params::FLASH_ERR_PROTECTED;
                            end else if (CMD_LEN != 24'd0) begin
                                state <= state_t_PROGRAM_WREN;
                            end
                        end
                        params::FLASH_OP_REBOOT: begin
                            reboot <= 1'b1;
                        end
                        default: begin
                            err <= params::FLASH_ERR_INVALID;
                        end
                    endcase
                end
            end
            state_t_SELECT: begin
                cs_n <= 1'b0;
                div <= div + 2'd1;
                if (div == 2'd3) begin
                    state <= state_t_SEND;
                end
            end
            state_t_SEND: begin
                div <= div + 2'd1;
                sck <= (div == 2'd1) || (div == 2'd2);
                if (div == 2'd0) begin
                    mosi <= tx[31];
                    tx <= {tx[30:0], 1'b0};
                end
                if (div == 2'd3) begin
                    bit_cnt <= bit_cnt + 6'd1;
                    if (bit_cnt == tx_bits - 6'd1) begin
                        bit_cnt <= 6'd0;
                        if (rx_left != 24'd0) begin
                            state <= state_t_RECV;
                        end else if (wr_left != 9'd0) begin
                            state <= state_t_WRITE;
                        end else begin
                            state <= state_t_DESELECT;
                        end
                    end
                end
            end
            state_t_RECV: begin
                div <= div + 2'd1;
                sck <= (div == 2'd1) || (div == 2'd2);
                if (div == 2'd0) begin
                    mosi <= 1'b0;
                end
                if (div == 2'd2) begin
                    rx <= {rx[6:0], miso_q};
                end
                if (div == 2'd3) begin
                    bit_cnt <= bit_cnt + 6'd1;
                    if (bit_cnt == 6'd7) begin
                        bit_cnt <= 6'd0;
                        received <= {received[15:0], rx};
                        crc <= crc32_update(crc, rx);
                        rx_left <= rx_left - 24'd1;
                        if (rx_left == 24'd1) begin
                            state <= state_t_DESELECT;
                        end
                    end
                end
            end
            state_t_WRITE: begin
                div <= div + 2'd1;
                sck <= (div == 2'd1) || (div == 2'd2);
                if (div == 2'd0) begin
                    if (bit_cnt == 6'd0) begin
                        mosi <= BUF_BYTE[7];
                        wr_byte <= {BUF_BYTE[6:0], 1'b0};
                        buf_idx <= buf_idx + 10'd1;
                    end else begin
                        mosi <= wr_byte[7];
                        wr_byte <= {wr_byte[6:0], 1'b0};
                    end
                end
                if (div == 2'd3) begin
                    bit_cnt <= bit_cnt + 6'd1;
                    if (bit_cnt == 6'd7) begin
                        bit_cnt <= 6'd0;
                        wr_left <= wr_left - 9'd1;
                        if (wr_left == 9'd1) begin
                            state <= state_t_DESELECT;
                        end
                    end
                end
            end
            state_t_DESELECT: begin
                sck <= 1'b0;
                mosi <= 1'b0;
                cs_n <= 1'b1;
                div <= div + 2'd1;
                if (div == 2'd3) begin
                    state <= ret;
                end
            end
            state_t_ERASE_WREN: begin
                if (!erase_target_ok) begin
                    err <= params::FLASH_ERR_PROTECTED;
                    state <= state_t_FINISH;
                end else begin
                    tx <= {SPI_WREN, 24'd0};
                    tx_bits <= 6'd8;
                    ret <= state_t_ERASE_CMD;
                    state <= state_t_SELECT;
                end
            end
            state_t_ERASE_CMD: begin
                tx <= {SPI_SE, addr_cur};
                tx_bits <= 6'd32;
                addr_cur <= addr_cur + 24'h010000;
                sectors_left <= sectors_left - 9'd1;
                ret <= state_t_POLL;
                state <= state_t_SELECT;
            end
            state_t_PROGRAM_WREN: begin
                if (!program_target_ok) begin
                    err <= params::FLASH_ERR_PROTECTED;
                    state <= state_t_FINISH;
                end else begin
                    tx <= {SPI_WREN, 24'd0};
                    tx_bits <= 6'd8;
                    ret <= state_t_PROGRAM_CMD;
                    state <= state_t_SELECT;
                end
            end
            state_t_PROGRAM_CMD: begin
                tx <= {SPI_PP, addr_cur};
                tx_bits <= 6'd32;
                wr_left <= page_bytes;
                addr_cur <= addr_cur + {15'd0, page_bytes};
                len_left <= len_left - {15'd0, page_bytes};
                ret <= state_t_POLL;
                state <= state_t_SELECT;
            end
            state_t_POLL: begin
                polls <= polls + 16'd1;
                tx <= {SPI_RDSR, 24'd0};
                tx_bits <= 6'd8;
                rx_left <= 24'd1;
                ret <= state_t_POLL_CHECK;
                state <= state_t_SELECT;
            end
            state_t_POLL_CHECK: begin
                wait_cnt <= 16'd0;
                if (!received[0]) begin
                    state <= state_t_NEXT;
                end else if (polls >= 16'(POLL_LIMIT)) begin
                    err <= params::FLASH_ERR_TIMEOUT;
                    state <= state_t_FINISH;
                end else begin
                    state <= state_t_POLL_WAIT;
                end
            end
            state_t_POLL_WAIT: begin
                wait_cnt <= wait_cnt + 16'd1;
                if (wait_cnt == 16'((POLL_INTERVAL - 1))) begin
                    state <= state_t_POLL;
                end
            end
            state_t_NEXT: begin
                polls <= 16'd0;
                ret <= state_t_FINISH;
                if ((op == params::FLASH_OP_ERASE) && (sectors_left != 9'd0)) begin
                    state <= state_t_ERASE_WREN;
                end else if ((op == params::FLASH_OP_PROGRAM) && (len_left != 24'd0)) begin
                    state <= state_t_PROGRAM_WREN;
                end else begin
                    state <= state_t_FINISH;
                end
            end
            state_t_FINISH: begin
                if (op == params::FLASH_OP_CRC32) begin
                    result <= ~crc;
                end else begin
                    result <= 32'd0;
                end
                done <= 1'b1;
                state <= state_t_IDLE;
            end
            default: begin
                state <= state_t_IDLE;
            end
        endcase
    end
endmodule
