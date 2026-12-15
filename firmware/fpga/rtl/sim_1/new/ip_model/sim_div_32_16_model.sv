`timescale 1ns / 1ps
module sim_div_32_16_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic [31:0] dividend;
  logic [15:0] divisor;
  logic tuser;
  logic ip_valid, model_valid;
  logic ip_user, model_user;
  logic [47:0] ip_data, model_data;

  div_32_16 ip (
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

  div_32_16_model model (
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

  function automatic logic [31:0] pick_dividend(int kind);
    case (kind)
      0: return 32'd0;
      1: return 32'd1;
      2: return {32{1'b1}};
      3: return 32'(sim_helper_random.range(32'hFFFF, 0));
      default: return 32'(sim_helper_random.range(32'hFFFF_FFFF, 0));
    endcase
  endfunction

  function automatic logic [15:0] pick_divisor(int kind);
    case (kind)
      0: return 16'd0;
      1: return 16'd1;
      2: return {16{1'b1}};
      3: return 16'(sim_helper_random.range(16'hFF, 1));
      default: return 16'(sim_helper_random.range(16'hFFFF, 0));
    endcase
  endfunction

  initial begin
    dividend = '0;
    divisor = '0;
    tuser = 1'b0;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      dividend <= pick_dividend(int'(sim_helper_random.range(5, 0)));
      divisor <= pick_divisor(int'(sim_helper_random.range(5, 0)));
      tuser <= 1'(sim_helper_random.range(1, 0));
      if (i >= 64) begin
        `ASSERT_EQ(ip_valid, model_valid);
        `ASSERT_EQ(ip_user, model_user);
        `ASSERT_EQ(ip_data, model_data);
      end
    end

    $display("OK! sim_div_32_16_model");
    $finish();
  end

endmodule
