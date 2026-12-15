`timescale 1ns / 1ps
module sim_bram_tdp_model ();

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  logic CPU_CKIO = 1'b0;
  initial forever #6.667 CPU_CKIO = ~CPU_CKIO;

  logic [5:0] done;

  bram_tdp_harness #(
      .IP(0),
      .ADDR_A(8),
      .WIDTH_B(16),
      .ADDR_B(8),
      .REG_A(1),
      .B_ALWAYS(1)
  ) controller (
      .CLKA (CPU_CKIO),
      .CLKB (CLK),
      .START(locked),
      .DONE (done[0])
  );

  bram_tdp_harness #(
      .IP(1),
      .ADDR_A(15),
      .WIDTH_B(8),
      .ADDR_B(16),
      .INIT(16'h00FF)
  ) mod (
      .CLKA (CPU_CKIO),
      .CLKB (CLK),
      .START(locked),
      .DONE (done[1])
  );

  bram_tdp_harness #(
      .IP(2),
      .ADDR_A(5),
      .WIDTH_B(256),
      .ADDR_B(1),
      .INIT(16'hFFFF)
  ) output_mask (
      .CLKA (CPU_CKIO),
      .CLKB (CLK),
      .START(locked),
      .DONE (done[2])
  );

  bram_tdp_harness #(
      .IP(3),
      .ADDR_A(7),
      .WIDTH_B(8),
      .ADDR_B(8)
  ) phase_corr (
      .CLKA (CPU_CKIO),
      .CLKB (CLK),
      .START(locked),
      .DONE (done[3])
  );

  bram_tdp_harness #(
      .IP(4),
      .ADDR_A(8),
      .WIDTH_B(16),
      .ADDR_B(8),
      .MEM_FILE("../../../../rtl/sim_1/new/ip_model/asin.mem")
  ) pwe_table (
      .CLKA (CPU_CKIO),
      .CLKB (CLK),
      .START(locked),
      .DONE (done[4])
  );

  bram_tdp_harness #(
      .IP(5),
      .ADDR_A(params::EmissionWrAddrWidth),
      .WIDTH_B(64),
      .ADDR_B(params::EmissionRdAddrWidth),
      .B_WRITE(0)
  ) emission (
      .CLKA (CPU_CKIO),
      .CLKB (CLK),
      .START(locked),
      .DONE (done[5])
  );

  initial begin
    @(posedge locked);
    wait (&done);
    $display("OK! sim_bram_tdp_model");
    $finish();
  end

endmodule

module bram_tdp_harness #(
    parameter int IP = 0,
    parameter int ADDR_A = 8,
    parameter int WIDTH_B = 16,
    parameter int ADDR_B = 8,
    parameter bit REG_A = 0,
    parameter logic [15:0] INIT = 0,
    parameter string MEM_FILE = "",
    parameter bit B_WRITE = 1,
    parameter bit B_ALWAYS = 0,
    parameter int EPOCHS = 100,
    parameter int EPOCH_CYCLES = 2000
) (
    input  wire  CLKA,
    input  wire  CLKB,
    input  wire  START,
    output logic DONE
);

  `include "define.vh"

  localparam int L = (ADDR_A - 1 < 6) ? ADDR_A - 1 : 6;
  localparam int P = ADDR_A - 1 - L;
  localparam int R = (WIDTH_B > 16) ? WIDTH_B / 16 : 1;
  localparam int LOG_R = $clog2(R);

  sim_helper_random rnd ();

  logic ena = 1'b0;
  logic wea = 1'b0;
  logic [ADDR_A-1:0] addra = '0;
  logic [15:0] dina = '0;
  logic [15:0] ip_douta;
  logic [15:0] model_douta;
  logic enb = 1'b0;
  logic web = 1'b0;
  logic [ADDR_B-1:0] addrb = '0;
  logic [WIDTH_B-1:0] dinb = '0;
  logic [WIDTH_B-1:0] ip_doutb;
  logic [WIDTH_B-1:0] model_doutb;

  logic side = 1'b0;
  logic [P > 0 ? P-1 : 0:0] page = '0;
  logic a_run = 1'b0;
  logic b_run = 1'b0;
  logic checking = 1'b0;

  function automatic logic [ADDR_B-1:0] b_addr(input logic s, input logic [P > 0 ? P-1 : 0:0] pg);
    logic [ADDR_A-1:0] j;
    logic [L-1:0] low;
    low = L'(rnd.range((1 << L) - 1, 0));
    if (P > 0) j = {s, pg[P>0?P-1 : 0:0], low};
    else j = ADDR_A'({s, low});
    if (WIDTH_B == 8) return ADDR_B'({j, 1'(rnd.range(1, 0))});
    else return ADDR_B'(j >> LOG_R);
  endfunction

  bram_tdp_model #(
      .ADDR_A(ADDR_A),
      .WIDTH_B(WIDTH_B),
      .ADDR_B(ADDR_B),
      .REG_A(REG_A),
      .INIT(INIT),
      .MEM_FILE(MEM_FILE)
  ) model (
      .clka (CLKA),
      .ena  (ena),
      .wea  (wea),
      .addra(addra),
      .dina (dina),
      .douta(model_douta),
      .clkb (CLKB),
      .enb  (B_ALWAYS ? 1'b1 : enb),
      .web  (web),
      .addrb(addrb),
      .dinb (dinb),
      .doutb(model_doutb)
  );

  generate
    case (IP)
      0: begin : g_ip
        BRAM_CONTROLLER ip (
            .clka (CLKA),
            .ena  (ena),
            .wea  (wea),
            .addra(addra),
            .dina (dina),
            .douta(ip_douta),
            .clkb (CLKB),
            .web  (web),
            .addrb(addrb),
            .dinb (dinb),
            .doutb(ip_doutb)
        );
      end
      1: begin : g_ip
        BRAM_MOD ip (
            .clka (CLKA),
            .ena  (ena),
            .wea  (wea),
            .addra(addra),
            .dina (dina),
            .douta(ip_douta),
            .clkb (CLKB),
            .enb  (enb),
            .web  (web),
            .addrb(addrb),
            .dinb (dinb),
            .doutb(ip_doutb)
        );
      end
      2: begin : g_ip
        BRAM_OUTPUT_MASK ip (
            .clka (CLKA),
            .ena  (ena),
            .wea  (wea),
            .addra(addra),
            .dina (dina),
            .douta(ip_douta),
            .clkb (CLKB),
            .enb  (enb),
            .web  (web),
            .addrb(addrb),
            .dinb (dinb),
            .doutb(ip_doutb)
        );
      end
      3: begin : g_ip
        BRAM_PHASE_CORR ip (
            .clka (CLKA),
            .ena  (ena),
            .wea  (wea),
            .addra(addra),
            .dina (dina),
            .douta(ip_douta),
            .clkb (CLKB),
            .enb  (enb),
            .web  (web),
            .addrb(addrb),
            .dinb (dinb),
            .doutb(ip_doutb)
        );
      end
      4: begin : g_ip
        BRAM_PWE_TABLE ip (
            .clka (CLKA),
            .ena  (ena),
            .wea  (wea),
            .addra(addra),
            .dina (dina),
            .douta(ip_douta),
            .clkb (CLKB),
            .enb  (enb),
            .web  (web),
            .addrb(addrb),
            .dinb (dinb),
            .doutb(ip_doutb)
        );
      end
      default:
      begin : g_ip
        bram_emission ip (
            .clka (CLKA),
            .ena  (ena),
            .wea  (wea),
            .addra(addra),
            .dina (dina),
            .clkb (CLKB),
            .enb  (enb),
            .addrb(addrb),
            .doutb(ip_doutb)
        );
      end
    endcase
  endgenerate

  always @(posedge CLKA) begin
    if (a_run) begin
      ena   <= rnd.range(3, 0) != 0;
      wea   <= 1'(rnd.range(1, 0));
      addra <= (P > 0) ? {side, page[P>0?P-1 : 0:0], L'(rnd.range((1 << L) - 1, 0))} : ADDR_A'({side, L'(rnd.range((1 << L) - 1, 0))});
      dina  <= 16'(rnd.range(16'hFFFF, 0));
    end else begin
      ena <= 1'b0;
      wea <= 1'b0;
    end
    if (checking && REG_A) begin
      `ASSERT_EQ(ip_douta, model_douta);
    end
  end

  always @(posedge CLKB) begin
    if (b_run) begin
      enb   <= rnd.range(3, 0) != 0;
      web   <= B_WRITE & 1'(rnd.range(1, 0));
      addrb <= b_addr(~side, page);
      for (int k = 0; k < WIDTH_B; k += 8) dinb[k+:8] <= 8'(rnd.range(8'hFF, 0));
    end else begin
      enb <= 1'b0;
      web <= 1'b0;
    end
    if (checking) begin
      `ASSERT_EQ(ip_doutb, model_doutb);
    end
  end

  initial begin
    DONE = 1'b0;
    @(posedge START);
    repeat (4) @(posedge CLKB);
    checking = 1'b1;
    for (int b = 0; b < (1 << ADDR_B) && b < 4096; b++) begin
      @(posedge CLKB);
      addrb <= ADDR_B'(b);
      enb   <= 1'b1;
    end
    @(posedge CLKB);
    enb <= 1'b0;
    repeat (4) @(posedge CLKB);
    for (int e = 0; e < EPOCHS; e++) begin
      @(posedge CLKB);
      addrb <= b_addr(~side, page);
      repeat (4) @(posedge CLKB);
      a_run = 1'b1;
      b_run = 1'b1;
      repeat (EPOCH_CYCLES) @(posedge CLKA);
      a_run = 1'b0;
      b_run = 1'b0;
      repeat (4) @(posedge CLKB);
      side = ~side;
      if (e % 4 == 3) page = (P > 0) ? rnd.range((1 << P) - 1, 0) : '0;
    end
    repeat (4) @(posedge CLKB);
    DONE = 1'b1;
  end

endmodule
