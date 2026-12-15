`timescale 1ns / 1ps
module sim_BRAM_ATAN_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic ena;
  logic [13:0] addra;
  logic [7:0] ip_dout, model_dout;

  BRAM_ATAN ip (
      .clka (CLK),
      .ena  (ena),
      .addra(addra),
      .douta(ip_dout)
  );

  BRAM_ATAN_model #(
      .MEM_FILE("../../../../rtl/sim_1/new/ip_model/atan.mem")
  ) model (
      .clka (CLK),
      .ena  (ena),
      .addra(addra),
      .douta(model_dout)
  );

  initial begin
    ena   = 1'b1;
    addra = '0;
    @(posedge locked);

    for (int i = 0; i < 16384 + 8; i++) begin
      @(posedge CLK);
      addra <= 14'(i);
      if (i >= 8) begin
        `ASSERT_EQ(ip_dout, model_dout);
      end
    end

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      ena   <= 1'(sim_helper_random.range(3, 0) != 0);
      addra <= 14'(sim_helper_random.range(14'h3FFF, 0));
      `ASSERT_EQ(ip_dout, model_dout);
    end

    $display("OK! sim_BRAM_ATAN_model");
    $finish();
  end

endmodule
