`timescale 1ns / 1ps
module sim_sub57_57_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic [56:0] a;
  logic [56:0] b;
  logic [57:0] ip_s, model_s;

  sub57_57 ip (
      .CLK(CLK),
      .A  (a),
      .B  (b),
      .S  (ip_s)
  );

  sub57_57_model model (
      .CLK(CLK),
      .A  (a),
      .B  (b),
      .S  (model_s)
  );

  function automatic logic [56:0] pick(int kind, logic [56:0] other);
    case (kind)
      0: return 57'd0;
      1: return 57'd1;
      2: return {57{1'b1}};
      3: return 57'(sim_helper_random.range(64'hFFFF, 0));
      4: return other + 57'(sim_helper_random.range(4, 0)) - 57'd2;
      default: return 57'(sim_helper_random.range(64'h01FF_FFFF_FFFF_FFFF, 0));
    endcase
  endfunction

  initial begin
    logic [56:0] next_a;
    a = '0;
    b = '0;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      next_a = pick(int'(sim_helper_random.range(6, 0)), b);
      a <= next_a;
      b <= pick(int'(sim_helper_random.range(6, 0)), next_a);
      if (i >= 16) begin
        `ASSERT_EQ(ip_s, model_s);
      end
    end

    $display("OK! sim_sub57_57_model");
    $finish();
  end

endmodule
