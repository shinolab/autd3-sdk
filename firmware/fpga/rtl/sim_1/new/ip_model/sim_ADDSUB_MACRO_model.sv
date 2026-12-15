`timescale 1ns / 1ps
module sim_ADDSUB_MACRO_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic [35:0] a;
  logic [35:0] b;
  logic add;

  logic [7:0] ip_s8, model_s8;
  logic [17:0] ip_s18, model_s18;
  logic [35:0] ip_s36, model_s36;

  ADDSUB_MACRO #(
      .DEVICE ("7SERIES"),
      .LATENCY(2),
      .WIDTH  (8)
  ) ip8 (
      .CARRYOUT(),
      .RESULT(ip_s8),
      .A(a[7:0]),
      .ADD_SUB(add),
      .B(b[7:0]),
      .CARRYIN(1'b0),
      .CE(1'b1),
      .CLK(CLK),
      .RST()
  );

  ADDSUB_MACRO_model #(
      .WIDTH(8)
  ) model8 (
      .CLK(CLK),
      .A(a[7:0]),
      .B(b[7:0]),
      .ADD_SUB(add),
      .RESULT(model_s8)
  );

  ADDSUB_MACRO #(
      .DEVICE ("7SERIES"),
      .LATENCY(2),
      .WIDTH  (18)
  ) ip18 (
      .CARRYOUT(),
      .RESULT(ip_s18),
      .A(a[17:0]),
      .ADD_SUB(add),
      .B(b[17:0]),
      .CARRYIN(1'b0),
      .CE(1'b1),
      .CLK(CLK),
      .RST()
  );

  ADDSUB_MACRO_model #(
      .WIDTH(18)
  ) model18 (
      .CLK(CLK),
      .A(a[17:0]),
      .B(b[17:0]),
      .ADD_SUB(add),
      .RESULT(model_s18)
  );

  ADDSUB_MACRO #(
      .DEVICE ("7SERIES"),
      .LATENCY(2),
      .WIDTH  (36)
  ) ip36 (
      .CARRYOUT(),
      .RESULT(ip_s36),
      .A(a),
      .ADD_SUB(add),
      .B(b),
      .CARRYIN(1'b0),
      .CE(1'b1),
      .CLK(CLK),
      .RST()
  );

  ADDSUB_MACRO_model #(
      .WIDTH(36)
  ) model36 (
      .CLK(CLK),
      .A(a),
      .B(b),
      .ADD_SUB(add),
      .RESULT(model_s36)
  );

  function automatic logic [35:0] pick(int kind);
    case (kind)
      0: return 36'd0;
      1: return 36'd1;
      2: return {36{1'b1}};
      3: return 36'(sim_helper_random.range(64'hFF, 0));
      4: return 36'(sim_helper_random.range(64'h3_FFFF, 0));
      default: return 36'(sim_helper_random.range(64'hF_FFFF_FFFF, 0));
    endcase
  endfunction

  initial begin
    a   = '0;
    b   = '0;
    add = 1'b1;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      a   <= pick(int'(sim_helper_random.range(5, 0)));
      b   <= pick(int'(sim_helper_random.range(5, 0)));
      add <= 1'(sim_helper_random.range(1, 0));
      if (i >= 16) begin
        `ASSERT_EQ(ip_s8, model_s8);
        `ASSERT_EQ(ip_s18, model_s18);
        `ASSERT_EQ(ip_s36, model_s36);
      end
    end

    $display("OK! sim_ADDSUB_MACRO_model");
    $finish();
  end

endmodule
