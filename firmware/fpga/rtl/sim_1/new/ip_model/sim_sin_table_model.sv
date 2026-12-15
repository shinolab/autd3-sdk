`timescale 1ns / 1ps
module sim_sin_table_model ();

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
  logic [7:0] dpra;
  logic [7:0] ip_spo, model_spo;
  logic [7:0] ip_dpo, model_dpo;

  sin_table ip (
      .a(a),
      .d('0),
      .dpra(dpra),
      .clk(CLK),
      .we(1'b0),
      .spo(ip_spo),
      .dpo(ip_dpo)
  );

  sin_table_model #(
      .MEM_FILE("../../../../rtl/sim_1/new/ip_model/sin.mem")
  ) model (
      .a(a),
      .dpra(dpra),
      .spo(model_spo),
      .dpo(model_dpo)
  );

  initial begin
    a = '0;
    dpra = '0;
    @(posedge locked);

    for (int i = 0; i < 256; i++) begin
      for (int j = 0; j < 256; j += 17) begin
        a = 8'(i);
        dpra = 8'(i + j);
        #1;
        `ASSERT_EQ(ip_spo, model_spo);
        `ASSERT_EQ(ip_dpo, model_dpo);
      end
    end

    $display("OK! sim_sin_table_model");
    $finish();
  end

endmodule
