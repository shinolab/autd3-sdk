module memory (
    input var logic CLK,
    memory_bus_if.bram_port MEM_BUS,
    cnt_bus_if.in_port CNT_BUS,
    phase_corr_bus_if.in_port PHASE_CORR_BUS,
    output_mask_bus_if.in_port OUTPUT_MASK_BUS,
    modulation_bus_if.in_port MOD_BUS,
    emission_bus_if.in_port EMISSION_BUS,
    pwe_table_bus_if.in_port PWE_TABLE_BUS,
    flash_bus_if.host_port FLASH_BUS,
    output var logic CPU_WATCHDOG_FIRED,
    output var settings::sync_ps_settings_t SYNC_PS_SETTINGS,
    input var settings::sync_ps_status_t SYNC_PS_STATUS,
    input var logic SYNC_TDC_CLK,
    output var settings::sync_tdc_ctl_t SYNC_TDC_CTL,
    input var settings::sync_tdc_status_t SYNC_TDC_STATUS,
    input var logic CLK_LOCKED,
    output var settings::clk_axi_req_t CLK_AXI_REQ,
    input var settings::clk_axi_resp_t CLK_AXI_RESP,
    output var logic CLK_GATE,
    output var logic [15-1:0] CYCLE_TICKS
);
    localparam logic [8-1:0] FlashBufSelect = params::BRAM_SELECT_FLASH_BUF;
    localparam logic [8-1:0] ModSelect = params::BRAM_SELECT_MOD;
    localparam logic [8-1:0] EmissionSelect = params::BRAM_SELECT_EMISSION;

    logic bus_clk;
    logic en;
    logic we;
    logic [16-1:0] addr;
    logic [8-1:0] select;
    logic [16-1:0] data_out;
    logic [16-1:0] ctl_dout;
    logic [16-1:0] flash_dout;
    logic [16-1:0] watchdog_dout;
    logic [16-1:0] sync_ps_dout;
    logic [16-1:0] clk_config_dout;
    logic [16-1:0] pwe_table_dout;
    logic [8-1:0] mod_value [params::NumBanks];
    logic [64-1:0] emission_value [params::NumBanks];

    typedef enum logic [3-1:0] {
        rd_sel_t_CTL,
        rd_sel_t_FLASH,
        rd_sel_t_WATCHDOG,
        rd_sel_t_SYNC_PS,
        rd_sel_t_CLK_CONFIG
    } rd_sel_t;

    rd_sel_t rd_sel;

    (* IOB = "TRUE" *)

    logic cs_n_iob;
    (* IOB = "TRUE" *)

    logic we_n_iob;
    (* IOB = "TRUE" *)

    logic [16-1:0] addr_iob;
    (* IOB = "TRUE" *)

    logic [16-1:0] data_iob;

    logic en_q;

    logic we_q;

    logic [16-1:0] addr_q;

    logic [16-1:0] data_q;

    logic we_done;

    logic mod_mem_wr_bank;

    logic mod_mem_wr_page;

    logic pattern_mem_wr_bank;

    logic [4-1:0] pattern_mem_wr_page;

    initial begin
        rd_sel = rd_sel_t_CTL;
        cs_n_iob = 1'b1;
        we_n_iob = 1'b1;
        addr_iob = '0;
        data_iob = '0;
        en_q = 1'b0;
        we_q = 1'b0;
        addr_q = '0;
        data_q = '0;
        we_done = 1'b0;
        mod_mem_wr_bank = 1'b0;
        mod_mem_wr_page = 1'b0;
        pattern_mem_wr_bank = 1'b0;
        pattern_mem_wr_page = '0;
    end

    always_comb bus_clk = MEM_BUS.BUS_CLK;

    always @ (posedge bus_clk) begin
        cs_n_iob <= MEM_BUS.CS_N;
        we_n_iob <= MEM_BUS.WE_N;
        addr_iob <= MEM_BUS.BRAM_ADDR;
        data_iob <= MEM_BUS.DATA_IN;
        en_q <= ~cs_n_iob;
        we_q <= ~we_n_iob;
        addr_q <= addr_iob;
        data_q <= data_iob;
        we_done <= (we_done | we) & ~we_n_iob;
    end

    always_comb we = en_q & we_q & ~we_n_iob & ~we_done;
    always_comb en = ((we) ? ( en_q ) : ( ~cs_n_iob ));
    always_comb addr = ((we) ? ( addr_q ) : ( addr_iob ));
    always_comb select = addr[15:8];
    always_comb MEM_BUS.DATA_OUT = data_out;

    always_comb begin
        case (rd_sel)
            rd_sel_t_FLASH: data_out = flash_dout;
            rd_sel_t_WATCHDOG: data_out = watchdog_dout;
            rd_sel_t_SYNC_PS: data_out = sync_ps_dout;
            rd_sel_t_CLK_CONFIG: data_out = clk_config_dout;
            default: data_out = ctl_dout;
        endcase
    end

    logic ctl_en;
    logic phase_corr_en;
    logic output_mask_en;
    logic flash_reg_en;
    logic flash_buf_en;
    logic pwe_table_en;
    logic watchdog_en;
    logic sync_ps_en;
    logic clk_config_en;
    logic mod_en [params::NumBanks];
    logic mod_rd_en [params::NumBanks];
    logic emission_en [params::NumBanks];
    logic emission_rd_en [params::NumBanks];

    always_comb ctl_en = (select == params::BRAM_SELECT_CONTROLLER) & en;
    always_comb phase_corr_en = (select == params::BRAM_SELECT_PHASE_CORR) & en;
    always_comb output_mask_en = (select == params::BRAM_SELECT_OUTPUT_MASK) & en;
    always_comb flash_reg_en = (select == params::BRAM_SELECT_FLASH) & en;
    always_comb flash_buf_en = (select[7:1] == FlashBufSelect[7:1]) & en;
    always_comb pwe_table_en = (select == params::BRAM_SELECT_PWE_TABLE) & en;
    always_comb watchdog_en = (select == params::BRAM_SELECT_WATCHDOG) & en;
    always_comb sync_ps_en = (select == params::BRAM_SELECT_SYNC_PS) & en;
    always_comb clk_config_en = (select == params::BRAM_SELECT_CLK) & en;
    for (genvar i = 0; i < params::NumBanks; i++) begin :gen_bank_en
        always_comb mod_en[i] = (select[7:6] == ModSelect[7:6]) & en & (mod_mem_wr_bank == i);
        always_comb mod_rd_en[i] = MOD_BUS.RD_EN & (MOD_BUS.BANK == i);
        always_comb emission_en[i] = (select[7:6] == EmissionSelect[7:6]) & en & (pattern_mem_wr_bank == i);
        always_comb emission_rd_en[i] = EMISSION_BUS.RD_EN & (EMISSION_BUS.BANK == i);
    end

    always @ (posedge bus_clk) begin
        if (flash_reg_en) begin
            rd_sel <= rd_sel_t_FLASH;
        end else if (watchdog_en) begin
            rd_sel <= rd_sel_t_WATCHDOG;
        end else if (sync_ps_en) begin
            rd_sel <= rd_sel_t_SYNC_PS;
        end else if (clk_config_en) begin
            rd_sel <= rd_sel_t_CLK_CONFIG;
        end else if (ctl_en) begin
            rd_sel <= rd_sel_t_CTL;
        end
    end

    always @ (posedge bus_clk) begin
        if (we & ctl_en) begin
            case (addr[7:0])
                params::ADDR_MOD_MEM_WR_BANK: mod_mem_wr_bank <= data_q[0];
                params::ADDR_MOD_MEM_WR_PAGE: mod_mem_wr_page <= data_q[0];
                params::ADDR_PATTERN_MEM_WR_BANK: pattern_mem_wr_bank <= data_q[0];
                params::ADDR_PATTERN_MEM_WR_PAGE: pattern_mem_wr_page <= data_q[3:0];
                default: begin
                end
            endcase
        end
    end

    `ifdef AUTD3_NATIVE_SIM
    bram_tdp_model #(
        .ADDR_A (8),
        .WIDTH_B (16),
        .ADDR_B (8),
        .REG_A (1)
    ) ctl_bram (
        .clka (bus_clk),
        .ena (ctl_en),
        .wea (we),
        .addra (addr[7:0]),
        .dina (data_q),
        .douta (ctl_dout),
        .clkb (CLK),
        .enb (1'b1),
        .web (CNT_BUS.WE),
        .addrb (CNT_BUS.ADDR),
        .dinb (CNT_BUS.DIN),
        .doutb (CNT_BUS.DOUT)
    );

    `else
    BRAM_CONTROLLER ctl_bram (
        .clka (bus_clk),
        .ena (ctl_en),
        .wea (we),
        .addra (addr[7:0]),
        .dina (data_q),
        .douta (ctl_dout),
        .clkb (CLK),
        .web (CNT_BUS.WE),
        .addrb (CNT_BUS.ADDR),
        .dinb (CNT_BUS.DIN),
        .doutb (CNT_BUS.DOUT)
    );
    `endif

    `ifdef AUTD3_NATIVE_SIM
    bram_tdp_model #(
        .ADDR_A (7),
        .WIDTH_B (8),
        .ADDR_B (8)
    ) phase_corr_bram (
        .clka (bus_clk),
        .ena (phase_corr_en),
        .wea (we),
        .addra (addr[6:0]),
        .dina (data_q),
        .douta (),
        .clkb (CLK),
        .enb (PHASE_CORR_BUS.RD_EN),
        .web (1'b0),
        .addrb (PHASE_CORR_BUS.IDX),
        .dinb (8'd0),
        .doutb (PHASE_CORR_BUS.VALUE)
    );

    `else
    BRAM_PHASE_CORR phase_corr_bram (
        .clka (bus_clk),
        .ena (phase_corr_en),
        .wea (we),
        .addra (addr[6:0]),
        .dina (data_q),
        .douta (),
        .clkb (CLK),
        .enb (PHASE_CORR_BUS.RD_EN),
        .web (1'b0),
        .dinb ('0),
        .addrb (PHASE_CORR_BUS.IDX),
        .doutb (PHASE_CORR_BUS.VALUE)
    );
    `endif

    `ifdef AUTD3_NATIVE_SIM
    bram_tdp_model #(
        .ADDR_A (5),
        .WIDTH_B (256),
        .ADDR_B (1),
        .INIT (16'hFFFF)
    ) output_mask_bram (
        .clka (bus_clk),
        .ena (output_mask_en),
        .wea (we),
        .addra (addr[4:0]),
        .dina (data_q),
        .douta (),
        .clkb (CLK),
        .enb (OUTPUT_MASK_BUS.RD_EN),
        .web (1'b0),
        .addrb (1'b0),
        .dinb (256'd0),
        .doutb (OUTPUT_MASK_BUS.VALUE)
    );

    `else
    BRAM_OUTPUT_MASK output_mask_bram (
        .clka (bus_clk),
        .ena (output_mask_en),
        .wea (we),
        .addra (addr[4:0]),
        .dina (data_q),
        .douta (),
        .clkb (CLK),
        .enb (OUTPUT_MASK_BUS.RD_EN),
        .web (1'b0),
        .dinb ('0),
        .addrb (1'b0),
        .doutb (OUTPUT_MASK_BUS.VALUE)
    );
    `endif

    flash_host flash_host_0 (
        .BUS_CLK (bus_clk),
        .CLK (CLK),
        .REG_EN (flash_reg_en),
        .BUF_EN (flash_buf_en),
        .WE (we),
        .ADDR (addr[8:0]),
        .DATA_IN (data_q),
        .DATA_OUT (flash_dout),
        .FLASH_BUS (FLASH_BUS)
    );

    always_comb PWE_TABLE_BUS.VALUE = pwe_table_dout[8:0];

    `ifdef AUTD3_NATIVE_SIM
    bram_tdp_model #(
        .ADDR_A (8),
        .WIDTH_B (16),
        .ADDR_B (8),
        .MEM_FILE ("rtl/sim_1/new/ip_model/asin.mem")
    ) pwe_table_bram (
        .clka (bus_clk),
        .ena (pwe_table_en),
        .wea (we),
        .addra (addr[7:0]),
        .dina (data_q),
        .douta (),
        .clkb (CLK),
        .enb (PWE_TABLE_BUS.RD_EN),
        .web (1'b0),
        .addrb (PWE_TABLE_BUS.IDX),
        .dinb (16'd0),
        .doutb (pwe_table_dout)
    );

    `else
    BRAM_PWE_TABLE pwe_table_bram (
        .clka (bus_clk),
        .ena (pwe_table_en),
        .wea (we),
        .addra (addr[7:0]),
        .dina (data_q),
        .douta (),
        .clkb (CLK),
        .enb (PWE_TABLE_BUS.RD_EN),
        .web (1'b0),
        .dinb ('0),
        .addrb (PWE_TABLE_BUS.IDX),
        .doutb (pwe_table_dout)
    );
    `endif

    cpu_watchdog cpu_watchdog_0 (
        .BUS_CLK (bus_clk),
        .CLK (CLK),
        .EN (watchdog_en),
        .WE (we),
        .ADDR (addr[7:0]),
        .DATA_IN (data_q),
        .DATA_OUT (watchdog_dout),
        .FIRED (CPU_WATCHDOG_FIRED)
    );

    sync_ps_regs sync_ps_regs_0 (
        .BUS_CLK (bus_clk),
        .CLK (CLK),
        .EN (sync_ps_en),
        .WE (we),
        .ADDR (addr[7:0]),
        .DATA_IN (data_q),
        .DATA_OUT (sync_ps_dout),
        .SETTINGS (SYNC_PS_SETTINGS),
        .STATUS (SYNC_PS_STATUS),
        .TDC_CLK (SYNC_TDC_CLK),
        .TDC_CTL (SYNC_TDC_CTL),
        .TDC_STATUS (SYNC_TDC_STATUS)
    );

    clk_config clk_config_0 (
        .BUS_CLK (bus_clk),
        .CLK (CLK),
        .EN (clk_config_en),
        .WE (we),
        .ADDR (addr[7:0]),
        .DATA_IN (data_q),
        .DATA_OUT (clk_config_dout),
        .LOCKED (CLK_LOCKED),
        .AXI_REQ (CLK_AXI_REQ),
        .AXI_RESP (CLK_AXI_RESP),
        .GATE (CLK_GATE),
        .CYCLE_TICKS (CYCLE_TICKS)
    );

    always_comb MOD_BUS.VALUE = mod_value[MOD_BUS.BANK];
    for (genvar i = 0; i < params::NumBanks; i++) begin :gen_mod_bram
        `ifdef AUTD3_NATIVE_SIM
        bram_tdp_model #(
            .ADDR_A (15),
            .WIDTH_B (8),
            .ADDR_B (16),
            .INIT (16'h00FF)
        ) mod_bram (
            .clka (bus_clk),
            .ena (mod_en[i]),
            .wea (we),
            .addra ({mod_mem_wr_page, addr[13:0]}),
            .dina (data_q),
            .douta (),
            .clkb (CLK),
            .enb (mod_rd_en[i]),
            .web (1'b0),
            .addrb (MOD_BUS.IDX),
            .dinb (8'd0),
            .doutb (mod_value[i])
        );

        `else
        BRAM_MOD mod_bram (
            .clka (bus_clk),
            .ena (mod_en[i]),
            .wea (we),
            .addra ({mod_mem_wr_page, addr[13:0]}),
            .dina (data_q),
            .douta (),
            .clkb (CLK),
            .enb (mod_rd_en[i]),
            .web ('0),
            .addrb (MOD_BUS.IDX),
            .dinb ('0),
            .doutb (mod_value[i])
        );
        `endif

    end

    always_comb EMISSION_BUS.VALUE = emission_value[EMISSION_BUS.BANK];
    for (genvar i = 0; i < params::NumBanks; i++) begin :gen_emission_bram

        bram_emission emission_bram (
            .clka (bus_clk),
            .ena (emission_en[i]),
            .wea (we),
            .addra ({pattern_mem_wr_page, addr[13:0]}),
            .dina (data_q),
            .clkb (CLK),
            .enb (emission_rd_en[i]),
            .addrb (EMISSION_BUS.ADDR),
            .doutb (emission_value[i])
        );

    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_mem_cnt__
    `ifdef __veryl_wavedump_autd3_fpga_test_mem_cnt__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_mem_cnt.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_mem_emission_foci__
    `ifdef __veryl_wavedump_autd3_fpga_test_mem_emission_foci__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_mem_emission_foci.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_mem_emission_raw__
    `ifdef __veryl_wavedump_autd3_fpga_test_mem_emission_raw__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_mem_emission_raw.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_mem_mod__
    `ifdef __veryl_wavedump_autd3_fpga_test_mem_mod__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_mem_mod.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_mem_pwe_table__
    `ifdef __veryl_wavedump_autd3_fpga_test_mem_pwe_table__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_mem_pwe_table.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_sync_ps_regs__
    `ifdef __veryl_wavedump_autd3_fpga_test_sync_ps_regs__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_sync_ps_regs.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_sync_ps_stats__
    `ifdef __veryl_wavedump_autd3_fpga_test_sync_ps_stats__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_sync_ps_stats.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
