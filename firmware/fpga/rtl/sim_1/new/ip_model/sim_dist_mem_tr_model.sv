`timescale 1ns / 1ps
module sim_dist_mem_tr_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  logic [7:0] tr_a;
  logic [31:0] ip_tr, model_tr;

  dist_mem_tr ip_tr_rom (
      .a  (tr_a),
      .spo(ip_tr)
  );

  dist_mem_tr_model #(
      .MEM_FILE("../../../../rtl/sim_1/new/ip_model/tr.mem")
  ) model_tr_rom (
      .a  (tr_a),
      .spo(model_tr)
  );

  initial begin
    tr_a = '0;
    @(posedge locked);

    for (int i = 0; i < 256; i++) begin
      tr_a = 8'(i);
      #1;
      `ASSERT_EQ(ip_tr, model_tr);
    end

    $display("OK! sim_dist_mem_tr_model");
    $finish();
  end

endmodule
