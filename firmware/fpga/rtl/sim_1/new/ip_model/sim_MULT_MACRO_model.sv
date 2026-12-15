`timescale 1ns / 1ps
module sim_MULT_MACRO_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic signed [17:0] a18, b18;
  logic signed [35:0] ip_p18, model_p18;
  logic signed [15:0] a16;
  logic signed [ 7:0] b8;
  logic signed [23:0] ip_p16, model_p16;

  MULT_MACRO #(
      .DEVICE ("7SERIES"),
      .LATENCY(3),
      .WIDTH_A(18),
      .WIDTH_B(18)
  ) ip18 (
      .P  (ip_p18),
      .A  (a18),
      .B  (b18),
      .CE (1'b1),
      .CLK(CLK),
      .RST()
  );

  MULT_MACRO_model #(
      .WIDTH_A(18),
      .WIDTH_B(18)
  ) model18 (
      .CLK(CLK),
      .A  (a18),
      .B  (b18),
      .P  (model_p18)
  );

  MULT_MACRO #(
      .DEVICE ("7SERIES"),
      .LATENCY(3),
      .WIDTH_A(16),
      .WIDTH_B(8)
  ) ip16 (
      .P  (ip_p16),
      .A  (a16),
      .B  (b8),
      .CE (1'b1),
      .CLK(CLK),
      .RST()
  );

  MULT_MACRO_model #(
      .WIDTH_A(16),
      .WIDTH_B(8)
  ) model16 (
      .CLK(CLK),
      .A  (a16),
      .B  (b8),
      .P  (model_p16)
  );

  initial begin
    a18 = '0;
    b18 = '0;
    a16 = '0;
    b8  = '0;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      a18 <= 18'(sim_helper_random.range(18'h3FFFF, 0));
      b18 <= 18'(sim_helper_random.range(18'h3FFFF, 0));
      a16 <= 16'(sim_helper_random.range(16'hFFFF, 0));
      b8  <= 8'(sim_helper_random.range(8'hFF, 0));
      if (i >= 16) begin
        `ASSERT_EQ(ip_p18, model_p18);
        `ASSERT_EQ(ip_p16, model_p16);
      end
    end

    $display("OK! sim_MULT_MACRO_model");
    $finish();
  end

endmodule
