`timescale 1ns / 1ps
module sim_sqrt_36_model ();

  `include "define.vh"

  logic CLK;
  logic locked;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME()
  );

  sim_helper_random sim_helper_random ();

  logic [39:0] din;
  logic tuser;
  logic ip_valid, model_valid;
  logic ip_user, model_user;
  logic [23:0] ip_data, model_data;

  sqrt_36 ip (
      .aclk(CLK),
      .s_axis_cartesian_tvalid(1'b1),
      .s_axis_cartesian_tuser(tuser),
      .s_axis_cartesian_tdata(din),
      .m_axis_dout_tvalid(ip_valid),
      .m_axis_dout_tuser(ip_user),
      .m_axis_dout_tdata(ip_data)
  );

  sqrt_36_model model (
      .aclk(CLK),
      .s_axis_cartesian_tvalid(1'b1),
      .s_axis_cartesian_tuser(tuser),
      .s_axis_cartesian_tdata(din),
      .m_axis_dout_tvalid(model_valid),
      .m_axis_dout_tuser(model_user),
      .m_axis_dout_tdata(model_data)
  );

  function automatic logic [39:0] pick(int kind);
    automatic logic [39:0] r = 40'(sim_helper_random.range(64'h3_FFFF, 0));
    case (kind)
      0: return 40'd0;
      1: return {4'd0, {36{1'b1}}};
      2: return r * r;
      3: return r * r - 40'd1;
      4: return r * r + 40'd1;
      5: return 40'(sim_helper_random.range(64'hFFFF, 0));
      6: return 40'(sim_helper_random.range(64'hFF_FFFF_FFFF, 0));
      default: return 40'(sim_helper_random.range(64'hF_FFFF_FFFF, 0));
    endcase
  endfunction

  initial begin
    din   = '0;
    tuser = 1'b0;
    @(posedge locked);

    for (int i = 0; i < 200000; i++) begin
      @(posedge CLK);
      din   <= pick(int'(sim_helper_random.range(7, 0)));
      tuser <= 1'(sim_helper_random.range(1, 0));
      if (i >= 32) begin
        `ASSERT_EQ(ip_valid, model_valid);
        `ASSERT_EQ(ip_user, model_user);
        `ASSERT_EQ(ip_data, model_data);
      end
    end

    $display("OK! sim_sqrt_36_model");
    $finish();
  end

endmodule
