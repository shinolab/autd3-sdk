`timescale 1ns / 1ps
module sim_time_cnt_generator ();

  `include "define.vh"

  localparam int T = 512;

  logic CLK = 1'b0;
  always #25 CLK = ~CLK;

  logic [56:0] sys_time = '0;
  logic skip_one_assert = 1'b0;
  logic [9:0] carrier_n = 10'd512;
  logic [9:0] time_cnt;
  logic update;
  logic pwm_out;

  time_cnt_generator time_cnt_generator (
      .CLK(CLK),
      .SYS_TIME(sys_time),
      .SKIP_ONE_ASSERT(skip_one_assert),
      .CARRIER_N(carrier_n),
      .TIME_CNT(time_cnt),
      .UPDATE(update)
  );

  pwm_generator pwm_generator (
      .CLK(CLK),
      .TIME_CNT(time_cnt),
      .RISE(9'd4),
      .FALL(9'd260),
      .PWM_OUT(pwm_out)
  );

  int update_cnt = 0;
  always @(posedge CLK) begin
    if (update) begin
      update_cnt <= update_cnt + 1;
      if (carrier_n == 10'd512) #1 `ASSERT_EQ(1'b1, ((time_cnt == 9'd0) || (time_cnt == 9'd1)));
    end
  end

  task automatic step(int n);
    @(negedge CLK);
    sys_time = sys_time + 57'(n);
    skip_one_assert = n == 2;
  endtask

  task automatic inject_at(longint at, int n);
    while (sys_time < at) step(1);
    step(n);
  endtask

  task automatic check_carrier(logic [9:0] n, int switch_at);
    int high, rises, last_rise, period, wait_cnt;
    logic pwm_prev;
    while (time_cnt !== switch_at[9:0]) step(1);
    carrier_n = n;
    wait_cnt  = 0;
    while (time_cnt !== 10'd0) begin
      step(1);
      wait_cnt++;
    end
    `ASSERT_EQ(1'b1, wait_cnt <= int'(n) + 1);
    for (int k = 0; k < 4; k++) begin
      for (int i = 0; i < n; i++) begin
        `ASSERT_EQ(10'(i), time_cnt);
        step(1);
      end
    end
    high = 0;
    rises = 0;
    last_rise = -1;
    period = 0;
    pwm_prev = pwm_out;
    for (int i = 0; i < 4 * n; i++) begin
      step(1);
      if (pwm_out) high++;
      if (pwm_out & ~pwm_prev) begin
        if (last_rise >= 0) period = i - last_rise;
        last_rise = i;
        rises++;
      end
      pwm_prev = pwm_out;
    end
    `ASSERT_EQ(4 * 256, high);
    `ASSERT_EQ(4, rises);
    `ASSERT_EQ(int'(n), period);
  endtask

  initial begin
    inject_at(4 * T, 0);
    inject_at(6 * T - 1, 0);
    inject_at(8 * T + 1, 0);
    inject_at(10 * T - 1, 2);
    inject_at(12 * T - 2, 2);
    inject_at(14 * T, 2);
    inject_at(16 * T + 4, 1);
    repeat (4) @(posedge CLK);

    `ASSERT_EQ(sys_time[56:9], update_cnt);

    check_carrier(10'd500, 505);
    check_carrier(10'd511, 498);
    check_carrier(10'd513, 509);
    check_carrier(10'd525, 511);
    check_carrier(10'd500, 520);
    check_carrier(10'd512, 498);
    repeat (4) @(posedge CLK);
    `ASSERT_EQ(sys_time[56:9], update_cnt);
    $display("OK!");
    $finish();
  end

endmodule
