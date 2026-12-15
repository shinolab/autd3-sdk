`timescale 1ns / 1ps
module sim_div_16_16_model ();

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
  logic [15:0] divisor;
  logic [ 9:0] tuser;

  logic ip_valid, model_valid;
  logic [9:0] ip_user, model_user;
  logic [31:0] ip_data, model_data;

  div_16_16 ip (
      .aclk(CLK),
      .s_axis_divisor_tvalid(1'b1),
      .s_axis_divisor_tdata(divisor),
      .s_axis_dividend_tvalid(1'b1),
      .s_axis_dividend_tuser(tuser),
      .s_axis_dividend_tdata(dividend),
      .m_axis_dout_tvalid(ip_valid),
      .m_axis_dout_tuser(ip_user),
      .m_axis_dout_tdata(ip_data)
  );

  div_16_16_model model (
      .aclk(CLK),
      .s_axis_divisor_tvalid(1'b1),
      .s_axis_divisor_tdata(divisor),
      .s_axis_dividend_tvalid(1'b1),
      .s_axis_dividend_tuser(tuser),
      .s_axis_dividend_tdata(dividend),
      .m_axis_dout_tvalid(model_valid),
      .m_axis_dout_tuser(model_user),
      .m_axis_dout_tdata(model_data)
  );

  function automatic logic [15:0] pick(int kind);
    case (kind)
      0: return 16'h0000;
      1: return 16'h0001;
      2: return 16'hFFFF;
      3: return 16'(sim_helper_random.range(16'h000F, 0));
      4: return 16'(sim_helper_random.range(16'h00FF, 0));
      default: return 16'(sim_helper_random.range(16'hFFFF, 0));
    endcase
  endfunction

  initial begin
    dividend = '0;
    divisor = '0;
    tuser = '0;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      dividend <= pick(int'(sim_helper_random.range(7, 0)));
      divisor <= pick(int'(sim_helper_random.range(7, 0)));
      tuser <= 10'(sim_helper_random.range(10'h3FF, 0));
      if (i >= 64) begin
        `ASSERT_EQ(ip_valid, model_valid);
        `ASSERT_EQ(ip_user, model_user);
        `ASSERT_EQ(ip_data, model_data);
      end
    end

    $display("OK! sim_div_16_16_model");
    $finish();
  end

endmodule
