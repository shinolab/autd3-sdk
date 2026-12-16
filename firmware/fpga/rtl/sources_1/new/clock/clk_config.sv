module clk_config (
    input var logic BUS_CLK,
    input var logic CLK,
    input var logic EN,
    input var logic WE,
    input var logic [8-1:0] ADDR,
    input var logic [16-1:0] DATA_IN,
    output var logic [16-1:0] DATA_OUT,
    input var logic LOCKED,
    output var settings::clk_axi_req_t AXI_REQ,
    input var settings::clk_axi_resp_t AXI_RESP,
    output var logic GATE,
    output var logic [15-1:0] CYCLE_TICKS
);
    typedef enum logic [3-1:0] {
        state_t_IDLE,
        state_t_GATE_WAIT,
        state_t_ISSUE,
        state_t_RESP,
        state_t_WAIT_UNLOCK,
        state_t_WAIT_LOCK
    } state_t;

    state_t state;

    logic [2-1:0] write_step;

    logic [12-1:0] gate_cnt;

    logic gate_req;

    logic [16-1:0] divclk_mult_reg;

    logic [10-1:0] mult_frac_reg;

    logic [8-1:0] out0_reg;

    logic [15-1:0] cycle_ticks_reg;

    logic cycle_ticks_toggle;

    logic [16-1:0] rdata;

    logic [11-1:0] awaddr;

    logic awvalid;

    logic [32-1:0] wdata;

    logic wvalid;

    logic bready;

    logic [15-1:0] cycle_ticks;

    logic locked_sync;
    logic cycle_ticks_written;
    logic busy;

    initial begin
        state = state_t_IDLE;
        write_step = 2'd0;
        gate_cnt = '0;
        gate_req = 1'b0;
        divclk_mult_reg = 16'h2801;
        mult_frac_reg = '0;
        out0_reg = 8'd50;
        cycle_ticks_reg = 15'(params::SyncCycleTicks);
        cycle_ticks_toggle = 1'b0;
        rdata = '0;
        awaddr = '0;
        awvalid = 1'b0;
        wdata = '0;
        wvalid = 1'b0;
        bready = 1'b0;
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

    always_comb AXI_REQ.AWADDR = awaddr;
    always_comb AXI_REQ.AWVALID = awvalid;
    always_comb AXI_REQ.WDATA = wdata;
    always_comb AXI_REQ.WVALID = wvalid;
    always_comb AXI_REQ.BREADY = bready;
    always_comb DATA_OUT = rdata;
    always_comb CYCLE_TICKS = cycle_ticks;
    always_comb busy = state != state_t_IDLE;

    always @ (posedge BUS_CLK) begin
        if (WE & EN) begin
            case (ADDR)
                params::ADDR_CLK_DIVCLK_MULT: divclk_mult_reg <= DATA_IN;
                params::ADDR_CLK_MULT_FRAC: mult_frac_reg <= DATA_IN[9:0];
                params::ADDR_CLK_OUT0: out0_reg <= DATA_IN[7:0];
                params::ADDR_CLK_CYCLE_TICKS: begin
                    cycle_ticks_reg <= DATA_IN[14:0];
                    cycle_ticks_toggle <= ~cycle_ticks_toggle;
                end
                default: begin
                end
            endcase
        end
        if (EN) begin
            case (ADDR)
                params::ADDR_CLK_STATUS: rdata <= {14'd0, locked_sync, busy};
                params::ADDR_CLK_DIVCLK_MULT: rdata <= divclk_mult_reg;
                params::ADDR_CLK_MULT_FRAC: rdata <= {6'd0, mult_frac_reg};
                params::ADDR_CLK_OUT0: rdata <= {8'd0, out0_reg};
                params::ADDR_CLK_CYCLE_TICKS: rdata <= {1'b0, cycle_ticks_reg};
                default: rdata <= 16'd0;
            endcase
        end
    end

    always @ (posedge BUS_CLK) begin
        case (state)
            state_t_IDLE: begin
                if (WE & EN & (ADDR == params::ADDR_CLK_CTL)) begin
                    gate_req <= 1'b1;
                    gate_cnt <= '0;
                    write_step <= 2'd0;
                    state <= state_t_GATE_WAIT;
                end
            end
            state_t_GATE_WAIT: begin
                gate_cnt <= gate_cnt + 12'd1;
                if (gate_cnt == 12'hFFF) begin
                    awaddr <= 11'h200;
                    wdata <= {6'd0, mult_frac_reg, divclk_mult_reg};
                    awvalid <= 1'b1;
                    wvalid <= 1'b1;
                    state <= state_t_ISSUE;
                end
            end
            state_t_ISSUE: begin
                if (AXI_RESP.AWREADY) begin
                    awvalid <= 1'b0;
                end
                if (AXI_RESP.WREADY) begin
                    wvalid <= 1'b0;
                end
                if ((~awvalid | AXI_RESP.AWREADY) & (~wvalid | AXI_RESP.WREADY)) begin
                    bready <= 1'b1;
                    state <= state_t_RESP;
                end
            end
            state_t_RESP: begin
                if (AXI_RESP.BVALID) begin
                    bready <= 1'b0;
                    if (write_step == 2'd2) begin
                        state <= state_t_WAIT_UNLOCK;
                    end else begin
                        if (write_step == 2'd0) begin
                            awaddr <= 11'h208;
                            wdata <= {24'd0, out0_reg};
                        end else begin
                            awaddr <= 11'h25C;
                            wdata <= 32'd3;
                        end
                        write_step <= write_step + 2'd1;
                        awvalid <= 1'b1;
                        wvalid <= 1'b1;
                        state <= state_t_ISSUE;
                    end
                end
            end
            state_t_WAIT_UNLOCK: begin
                if (~locked_sync) begin
                    state <= state_t_WAIT_LOCK;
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
