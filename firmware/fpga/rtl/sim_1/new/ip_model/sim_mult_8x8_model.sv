`timescale 1ns / 1ps
module sim_mult_8x8_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic [7:0] a;
  logic [7:0] b;
  logic [15:0] ip_p, model_p;

  mult_8x8 ip (
      .CLK(CLK),
      .A  (a),
      .B  (b),
      .P  (ip_p)
  );

  mult_8x8_model model (
      .CLK(CLK),
      .A  (a),
      .B  (b),
      .P  (model_p)
  );

  initial begin
    a = '0;
    b = '0;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      a <= 8'(sim_helper_random.range(8'hFF, 0));
      b <= 8'(sim_helper_random.range(8'hFF, 0));
      if (i >= 16) begin
        `ASSERT_EQ(ip_p, model_p);
      end
    end

    $display("OK! sim_mult_8x8_model");
    $finish();
  end

endmodule
