`timescale 1ns / 1ps
module sim_div_16_8_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic [15:0] dividend;
  logic [7:0] divisor;
  logic tuser;
  logic ip_valid, model_valid;
  logic ip_user, model_user;
  logic [23:0] ip_data, model_data;

  div_16_8 ip (
      .s_axis_dividend_tdata(dividend),
      .s_axis_dividend_tvalid(1'b1),
      .s_axis_dividend_tuser(tuser),
      .s_axis_divisor_tdata(divisor),
      .s_axis_divisor_tvalid(1'b1),
      .aclk(CLK),
      .m_axis_dout_tdata(ip_data),
      .m_axis_dout_tuser(ip_user),
      .m_axis_dout_tvalid(ip_valid)
  );

  div_16_8_model model (
      .s_axis_dividend_tdata(dividend),
      .s_axis_dividend_tvalid(1'b1),
      .s_axis_dividend_tuser(tuser),
      .s_axis_divisor_tdata(divisor),
      .s_axis_divisor_tvalid(1'b1),
      .aclk(CLK),
      .m_axis_dout_tdata(model_data),
      .m_axis_dout_tuser(model_user),
      .m_axis_dout_tvalid(model_valid)
  );

  initial begin
    dividend = '0;
    divisor = '0;
    tuser = 1'b0;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      dividend <= (sim_helper_random.range(3, 0) == 0) ? 16'(sim_helper_random.range(16'h07FF, 0)) : 16'(sim_helper_random.range(16'hFFFF, 0));
      divisor <= 8'(sim_helper_random.range(8'hFF, 0));
      tuser <= 1'(sim_helper_random.range(1, 0));
      if (i >= 16) begin
        `ASSERT_EQ(ip_valid, model_valid);
        `ASSERT_EQ(ip_user, model_user);
        `ASSERT_EQ(ip_data, model_data);
      end
    end

    $display("OK! sim_div_16_8_model");
    $finish();
  end

endmodule
