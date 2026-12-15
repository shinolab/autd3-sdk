`timescale 1ns / 1ps
module sim_div_48_24_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic [47:0] dividend;
  logic [23:0] divisor;
  logic tvalid;
  logic tuser;

  logic ip_dividend_tready, model_dividend_tready;
  logic ip_divisor_tready, model_divisor_tready;
  logic ip_valid, model_valid;
  logic ip_user, model_user;
  logic [71:0] ip_data, model_data;

  div_48_24 ip (
      .s_axis_dividend_tdata(dividend),
      .s_axis_dividend_tvalid(tvalid),
      .s_axis_dividend_tuser(tuser),
      .s_axis_dividend_tready(ip_dividend_tready),
      .s_axis_divisor_tdata(divisor),
      .s_axis_divisor_tvalid(1'b1),
      .s_axis_divisor_tready(ip_divisor_tready),
      .aclk(CLK),
      .m_axis_dout_tdata(ip_data),
      .m_axis_dout_tuser(ip_user),
      .m_axis_dout_tvalid(ip_valid)
  );

  div_48_24_model model (
      .s_axis_dividend_tdata(dividend),
      .s_axis_dividend_tvalid(tvalid),
      .s_axis_dividend_tuser(tuser),
      .s_axis_dividend_tready(model_dividend_tready),
      .s_axis_divisor_tdata(divisor),
      .s_axis_divisor_tvalid(1'b1),
      .s_axis_divisor_tready(model_divisor_tready),
      .aclk(CLK),
      .m_axis_dout_tdata(model_data),
      .m_axis_dout_tuser(model_user),
      .m_axis_dout_tvalid(model_valid)
  );

  function automatic logic [47:0] pick_dividend(int kind);
    case (kind)
      0: return 48'd0;
      1: return 48'd1;
      2: return {48{1'b1}};
      3: return 48'(sim_helper_random.range(64'hFFFF, 0));
      4: return 48'(sim_helper_random.range(64'hFFFF_FFFF, 0));
      default: return 48'(sim_helper_random.range(64'hFFFF_FFFF_FFFF, 0));
    endcase
  endfunction

  function automatic logic [23:0] pick_divisor(int kind);
    case (kind)
      0: return 24'd0;
      1: return 24'd1;
      2: return {24{1'b1}};
      3: return 24'(sim_helper_random.range(64'hFF, 1));
      4: return 24'(sim_helper_random.range(64'h1_0000, 1));
      default: return 24'(sim_helper_random.range(64'hFF_FFFF, 0));
    endcase
  endfunction

  initial begin
    dividend = '0;
    divisor = '0;
    tvalid = 1'b0;
    tuser = 1'b0;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      dividend <= pick_dividend(int'(sim_helper_random.range(6, 0)));
      divisor <= pick_divisor(int'(sim_helper_random.range(6, 0)));
      tvalid <= 1'(sim_helper_random.range(3, 0) != 0);
      tuser <= 1'(sim_helper_random.range(1, 0));
      if (i >= 64) begin
        `ASSERT_EQ(ip_dividend_tready, model_dividend_tready);
        `ASSERT_EQ(ip_divisor_tready, model_divisor_tready);
        `ASSERT_EQ(ip_valid, model_valid);
        if (ip_valid) begin
          `ASSERT_EQ(ip_user, model_user);
          `ASSERT_EQ(ip_data, model_data);
        end
      end
    end

    $display("OK! sim_div_48_24_model");
    $finish();
  end

endmodule
