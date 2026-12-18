module clk_config (
    input var logic BUS_CLK,
    input var logic CLK,
    input var logic EN,
    input var logic WE,
    input var logic [8-1:0] ADDR,
    input var logic [16-1:0] DATA_IN,
    output var logic [16-1:0] DATA_OUT,
    input var logic LOCKED,
    output var settings::clk_drp_req_t DRP_REQ,
    input var settings::clk_drp_resp_t DRP_RESP,
    output var logic GATE,
    output var logic [15-1:0] CYCLE_TICKS
);
    typedef enum logic [3-1:0] {
        state_t_IDLE,
        state_t_GATE_WAIT,
        state_t_WAIT_UNLOCK,
        state_t_READ,
        state_t_WRITE,
        state_t_WAIT_LOCK
    } state_t;

    state_t state;

    logic [12-1:0] gate_cnt;

    logic gate_req;

    logic [4-1:0] drp_len;

    logic [4-1:0] op_idx;

    logic rst;

    logic den;

    logic dwe;

    logic [16-1:0] di;

    logic [15-1:0] cycle_ticks_reg;

    logic cycle_ticks_toggle;

    logic [16-1:0] rdata;

    logic [15-1:0] cycle_ticks;

    logic [7-1:0] drp_addr [16];
    logic [16-1:0] drp_keep [16];
    logic [16-1:0] drp_data [16];

    logic locked_sync;
    logic cycle_ticks_written;
    logic busy;
    logic [4-1:0] entry;
    logic [7-1:0] op_addr;
    logic [16-1:0] op_keep;
    logic [16-1:0] op_data;

    initial begin
        state = state_t_IDLE;
        gate_cnt = '0;
        gate_req = 1'b0;
        drp_len = '0;
        op_idx = '0;
        rst = 1'b0;
        den = 1'b0;
        dwe = 1'b0;
        di = '0;
        cycle_ticks_reg = 15'(params::SyncCycleTicks);
        cycle_ticks_toggle = 1'b0;
        rdata = '0;
        cycle_ticks = 15'(params::SyncCycleTicks);
    end

    cdc_sync locked_cdc (
        .CLK (BUS_CLK),
        .D (LOCKED),
        .Q (locked_sync)
    );

    cdc_sync gate_cdc (
        .CLK (CLK),
        .D (gate_req),
        .Q (GATE)
    );

    cdc_toggle cycle_ticks_cdc (
        .CLK (CLK),
        .TOGGLE (cycle_ticks_toggle),
        .PULSE (cycle_ticks_written)
    );

    always_comb entry = op_idx - 4'd1;

    always_comb begin
        if (op_idx == 4'd0) begin
            op_addr = 7'h28;
            op_keep = 16'h0000;
            op_data = 16'hFFFF;
        end else begin
            op_addr = drp_addr[entry];
            op_keep = drp_keep[entry];
            op_data = drp_data[entry];
        end
    end

    always_comb DRP_REQ.DADDR = op_addr;
    always_comb DRP_REQ.DEN = den;
    always_comb DRP_REQ.DWE = dwe;
    always_comb DRP_REQ.DI = di;
    always_comb DRP_REQ.RST = rst;
    always_comb DATA_OUT = rdata;
    always_comb CYCLE_TICKS = cycle_ticks;
    always_comb busy = state != state_t_IDLE;

    always @ (posedge BUS_CLK) begin
        if (WE & EN) begin
            case (ADDR)
                params::ADDR_CLK_DRP_LEN: drp_len <= DATA_IN[3:0];
                params::ADDR_CLK_CYCLE_TICKS: begin
                    cycle_ticks_reg <= DATA_IN[14:0];
                    cycle_ticks_toggle <= ~cycle_ticks_toggle;
                end
                default: begin
                end
            endcase
            if ({ADDR[7:4], 4'h0} == params::ADDR_CLK_DRP_ADDR) begin
                drp_addr[ADDR[3:0]] <= DATA_IN[6:0];
            end
            if ({ADDR[7:4], 4'h0} == params::ADDR_CLK_DRP_KEEP) begin
                drp_keep[ADDR[3:0]] <= DATA_IN;
            end
            if ({ADDR[7:4], 4'h0} == params::ADDR_CLK_DRP_DATA) begin
                drp_data[ADDR[3:0]] <= DATA_IN;
            end
        end
        if (EN) begin
            case (ADDR)
                params::ADDR_CLK_STATUS: rdata <= {14'd0, locked_sync, busy};
                params::ADDR_CLK_CYCLE_TICKS: rdata <= {1'b0, cycle_ticks_reg};
                default: rdata <= 16'd0;
            endcase
        end
    end

    always @ (posedge BUS_CLK) begin
        den <= 1'b0;
        dwe <= 1'b0;
        case (state)
            state_t_IDLE: begin
                if (WE & EN & (ADDR == params::ADDR_CLK_CTL)) begin
                    gate_req <= 1'b1;
                    gate_cnt <= '0;
                    state <= state_t_GATE_WAIT;
                end
            end
            state_t_GATE_WAIT: begin
                gate_cnt <= gate_cnt + 12'd1;
                if (gate_cnt == 12'hFFF) begin
                    rst <= 1'b1;
                    state <= state_t_WAIT_UNLOCK;
                end
            end
            state_t_WAIT_UNLOCK: begin
                if (~locked_sync) begin
                    op_idx <= '0;
                    den <= 1'b1;
                    state <= state_t_READ;
                end
            end
            state_t_READ: begin
                if (DRP_RESP.DRDY) begin
                    di <= (DRP_RESP.DO & op_keep) | op_data;
                    den <= 1'b1;
                    dwe <= 1'b1;
                    state <= state_t_WRITE;
                end
            end
            state_t_WRITE: begin
                if (DRP_RESP.DRDY) begin
                    if (op_idx == drp_len) begin
                        rst <= 1'b0;
                        state <= state_t_WAIT_LOCK;
                    end else begin
                        op_idx <= op_idx + 4'd1;
                        den <= 1'b1;
                        state <= state_t_READ;
                    end
                end
            end
            state_t_WAIT_LOCK: begin
                if (locked_sync) begin
                    gate_req <= 1'b0;
                    state <= state_t_IDLE;
                end
            end
            default: state <= state_t_IDLE;
        endcase
    end

    always @ (posedge CLK) begin
        if (cycle_ticks_written) begin
            cycle_ticks <= cycle_ticks_reg;
        end
    end

endmodule

`ifdef __veryl_test_autd3_fpga_test_clk_config__
    `ifdef __veryl_wavedump_autd3_fpga_test_clk_config__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_clk_config.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
