`timescale 1ns / 1ps
module sim_swapchain ();

  `include "define.vh"

  localparam int TIME_BASE_TICKS = 10240;

  logic CLK;
  logic locked;
  logic [56:0] SYS_TIME;
  sim_helper_clk sim_helper_clk (
      .CLK(CLK),
      .LOCKED(locked),
      .SYS_TIME(SYS_TIME)
  );

  logic update_settings;
  logic req_rd_bank;
  logic [7:0] transition_mode;
  logic [63:0] transition_value;
  logic gpio_in[4];
  logic [params::NumBanks-1:0][15:0] rep;
  logic [params::NumBanks-1:0][15:0] cycle;
  logic [15:0] sync_idx[params::NumBanks];
  logic idx_updated[params::NumBanks];
  assign idx_updated[0] = SYS_TIME[8:0] == 9'd100;
  assign idx_updated[1] = SYS_TIME[8:0] == 9'd100;
  logic [15:0] idx[params::NumBanks];
  logic bank;
  logic stop;
  logic transition_pending;

  swapchain swapchain (
      .CLK(CLK),
      .SYS_TIME(SYS_TIME),
      .UPDATE_SETTINGS(update_settings),
      .REQ_RD_BANK(req_rd_bank),
      .TRANSITION_MODE(transition_mode),
      .TRANSITION_VALUE(transition_value),
      .CYCLE(cycle),
      .REP(rep),
      .SYNC_IDX(sync_idx),
      .IDX_UPDATED(idx_updated),
      .GPIO_IN(gpio_in),
      .BANK(bank),
      .STOP(stop),
      .TRANSITION_PENDING(transition_pending),
      .IDX(idx)
  );

  task automatic reset();
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 0;
    rep[0] <= 16'hFFFF;
    rep[1] <= 16'hFFFF;
    transition_mode <= params::TRANSITION_MODE_IMMEDIATE;
    transition_value <= 0;
    req_rd_bank <= 0;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    transition_mode <= params::TRANSITION_MODE_SYNC_IDX;
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);
  endtask

  task automatic test_sync_idx();
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 0;
    transition_mode <= params::TRANSITION_MODE_SYNC_IDX;
    transition_value <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // bank change to 1, immidiate
    @(posedge CLK);
    sync_idx[1] <= 1;
    rep[1] <= 16'hFFFF;
    req_rd_bank <= 1;
    transition_mode <= params::TRANSITION_MODE_IMMEDIATE;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    transition_mode <= params::TRANSITION_MODE_SYNC_IDX;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    // bank change to 0, wait for idx[0] == 0, repeat one time
    @(posedge CLK);
    sync_idx[1] <= 1;
    rep[0] <= 16'h0000;
    req_rd_bank <= 0;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, transition_pending);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 2;
    sync_idx[1] <= 2;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, transition_pending);
    `ASSERT_EQ(2, idx[0]);
    `ASSERT_EQ(2, idx[1]);

    // Index change to 0, change bank
    @(posedge CLK);
    sync_idx[0] <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(2, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(2, idx[1]);

    // Index change, first loop done
    @(posedge CLK);
    sync_idx[0] <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(2, idx[1]);

    // bank change to 1, wait for idx[1] == 0, repeat 2 times
    @(posedge CLK);
    rep[1] <= 32'h1;
    req_rd_bank <= 1;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(1, transition_pending);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(2, idx[1]);

    // Index change to 0, change bank
    @(posedge CLK);
    sync_idx[1] <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    // Index change, first loop done
    @(posedge CLK);
    sync_idx[1] <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    // Index change, second loop done, assert stop
    @(posedge CLK);
    sync_idx[1] <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // bank change to 1, immidiate
    @(posedge CLK);
    rep[1] <= 16'hFFFF;
    req_rd_bank <= 1;
    transition_mode <= params::TRANSITION_MODE_IMMEDIATE;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    transition_mode <= params::TRANSITION_MODE_SYNC_IDX;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);
  endtask

  task automatic test_gpio();
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 0;
    transition_mode <= params::TRANSITION_MODE_GPIO;
    transition_value <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // bank change to 1, immidiate
    @(posedge CLK);
    sync_idx[1] <= 1;
    rep[1] <= 16'hFFFF;
    req_rd_bank <= 1;
    transition_mode <= params::TRANSITION_MODE_IMMEDIATE;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    transition_mode <= params::TRANSITION_MODE_GPIO;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    // bank change to 0, wait for GPIO[0] and idx[0] changed, repeat one time
    @(posedge CLK);
    sync_idx[1] <= 1;
    rep[0] <= 16'h0000;
    req_rd_bank <= 0;
    gpio_in[0] <= 1'b1;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, transition_pending);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    // Index change, change bank
    @(posedge CLK);
    sync_idx[0] <= 2;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[0]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= sync_idx[0] + 1;
    gpio_in[0]  <= 1'b0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= sync_idx[0] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(2, idx[0]);

    // Index change, first loop done
    @(posedge CLK);
    sync_idx[0] <= sync_idx[0] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, idx[0]);

    // bank change to 1, wait for idx[1] changed, repeat 2 times
    @(posedge CLK);
    rep[1] <= 32'h1;
    req_rd_bank <= 1;
    gpio_in[0] <= 1'b1;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(1, transition_pending);
    `ASSERT_EQ(0, idx[0]);

    // Index change, change bank
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(2, idx[1]);

    // Index change, first loop done
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(2, idx[1]);

    // Index change, second loop done, assert stop
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, idx[1]);

    // bank change to 1, immidiate
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 0;
    rep[1] <= 16'hFFFF;
    req_rd_bank <= 1;
    transition_mode <= params::TRANSITION_MODE_IMMEDIATE;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    transition_mode <= params::TRANSITION_MODE_GPIO;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);
  endtask

  task automatic test_sys_time();
    #500000;
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 0;
    transition_mode <= params::TRANSITION_MODE_SYS_TIME;
    transition_value <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // bank change to 1, immidiate
    @(posedge CLK);
    sync_idx[1] <= 1;
    rep[1] <= 16'hFFFF;
    req_rd_bank <= 1;
    transition_mode <= params::TRANSITION_MODE_IMMEDIATE;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    transition_mode <= params::TRANSITION_MODE_SYS_TIME;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    @(posedge CLK);
    transition_value <= (SYS_TIME / TIME_BASE_TICKS + 1) * TIME_BASE_TICKS;

    // bank change to 0, repeat one time
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    rep[0] <= 16'h0000;
    req_rd_bank <= 0;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, transition_pending);
    `ASSERT_EQ(sync_idx[1], idx[1]);

    // wait
    while (1'b1) begin
      @(posedge CLK);
      @(negedge CLK);
      `ASSERT_EQ(1, bank);
      `ASSERT_EQ(0, stop);
      if (SYS_TIME == TIME_BASE_TICKS * 2 + 100) break;
    end

    // change bank
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[0]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= sync_idx[0] + 100;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= sync_idx[0] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(2, idx[0]);

    // Index change, first loop done
    @(posedge CLK);
    sync_idx[0] <= sync_idx[0] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, idx[0]);

    @(posedge CLK);
    transition_value <= (SYS_TIME / TIME_BASE_TICKS + 2) * TIME_BASE_TICKS;

    // bank change to 1, wait for for 5 clocks, repeat 2 times
    @(posedge CLK);
    rep[1] <= 32'h1;
    req_rd_bank <= 1;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, idx[0]);

    // wait
    while (1'b1) begin
      @(posedge CLK);
      @(negedge CLK);
      `ASSERT_EQ(0, bank);
      `ASSERT_EQ(1, stop);
      if (SYS_TIME == TIME_BASE_TICKS * 4 + 100) break;
    end

    // change bank
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(2, idx[1]);

    // Index change, first loop done
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(2, idx[1]);

    // Index change, second loop done, assert stop
    @(posedge CLK);
    sync_idx[1] <= sync_idx[1] + 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, idx[1]);

    // bank change to 1, immidiate
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 0;
    rep[1] <= 16'hFFFF;
    req_rd_bank <= 1;
    transition_mode <= params::TRANSITION_MODE_IMMEDIATE;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    transition_mode <= params::TRANSITION_MODE_SYS_TIME;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);
  endtask

  task automatic test_ext();
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 0;
    transition_mode <= params::TRANSITION_MODE_EXT;
    transition_value <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // bank change to 1, immidiate
    @(posedge CLK);
    sync_idx[1] <= 1;
    rep[1] <= 16'hFFFF;
    req_rd_bank <= 1;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    // bank change to 0, wait for idx[1] == 0
    @(posedge CLK);
    sync_idx[1] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(1, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 2;
    sync_idx[1] <= 2;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(2, idx[0]);
    `ASSERT_EQ(2, idx[1]);

    // Index change to 0, change bank
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 1;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change, change bank to 1
    @(posedge CLK);
    sync_idx[0] <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, idx[1]);

    // Index change
    @(posedge CLK);
    sync_idx[0] <= 1;
    sync_idx[1] <= 3;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(1, idx[0]);
    `ASSERT_EQ(3, idx[1]);

    // Index change, change bank to 0
    @(posedge CLK);
    sync_idx[0] <= 2;
    sync_idx[1] <= 0;
    @(posedge CLK);
    @(negedge CLK);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(2, idx[0]);
    `ASSERT_EQ(0, idx[1]);
  endtask

  task automatic latch(input logic req, input logic [7:0] mode, input logic [63:0] value);
    @(posedge CLK);
    req_rd_bank <= req;
    transition_mode <= mode;
    transition_value <= value;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
  endtask

  task automatic step_idx(input int b, input logic [15:0] v);
    @(posedge CLK);
    sync_idx[b] <= v;
    @(posedge CLK);
    @(negedge CLK);
  endtask

  task automatic arm_finite_bank0(input logic [15:0] r);
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 1;
    rep[1] <= 16'hFFFF;
    latch(1, params::TRANSITION_MODE_IMMEDIATE, 0);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, transition_pending);

    @(posedge CLK);
    rep[0] <= r;
    latch(0, params::TRANSITION_MODE_SYNC_IDX, 0);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(1, transition_pending);

    step_idx(0, 1);
    `ASSERT_EQ(1, bank);
    step_idx(0, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
  endtask

  task automatic test_hold_stopped_finite_bank();
    arm_finite_bank0(16'h0000);

    step_idx(0, 1);
    `ASSERT_EQ(0, stop);
    step_idx(0, 2);
    `ASSERT_EQ(0, stop);
    step_idx(0, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);

    @(posedge CLK);
    rep[1] <= 16'h0001;
    latch(0, params::TRANSITION_MODE_SYNC_IDX, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, transition_pending);

    for (int i = 0; i < 9; i++) begin
      step_idx(0, 16'((i + 1) % 3));
      step_idx(1, 16'((i + 2) % 3));
      `ASSERT_EQ(0, bank);
      `ASSERT_EQ(1, stop);
      `ASSERT_EQ(0, transition_pending);
    end
  endtask

  task automatic test_hold_running_finite_loop();
    arm_finite_bank0(16'h0001);

    step_idx(0, 1);
    step_idx(0, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);

    step_idx(0, 1);
    @(posedge CLK);
    rep[1] <= 16'h0000;
    latch(0, params::TRANSITION_MODE_SYNC_IDX, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);

    step_idx(0, 2);
    `ASSERT_EQ(0, stop);
    step_idx(0, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, transition_pending);
  endtask

  task automatic test_pending_transition_params_latched();
    logic [63:0] far_future;
    @(posedge CLK);
    sync_idx[0] <= 1;
    sync_idx[1] <= 1;
    rep[0] <= 16'hFFFF;
    rep[1] <= 16'h0000;
    far_future = (SYS_TIME / TIME_BASE_TICKS + 1000) * TIME_BASE_TICKS;
    latch(1, params::TRANSITION_MODE_SYS_TIME, far_future);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, transition_pending);

    repeat (32) @(posedge CLK);
    latch(1, params::TRANSITION_MODE_SYS_TIME, far_future);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, transition_pending);

    @(posedge CLK);
    rep[0] <= 16'h0000;
    transition_mode <= params::TRANSITION_MODE_SYNC_IDX;
    transition_value <= 0;
    req_rd_bank <= 0;
    step_idx(1, 2);
    step_idx(1, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, transition_pending);
    step_idx(1, 1);

    latch(0, params::TRANSITION_MODE_SYNC_IDX, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, transition_pending);

    step_idx(1, 2);
    step_idx(1, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, transition_pending);

    step_idx(0, 2);
    step_idx(0, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);

    step_idx(0, 1);
    step_idx(0, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
  endtask

  task automatic latch_with_idx(input int b, input logic [15:0] v, input logic req, input logic [7:0] mode, input logic [63:0] value);
    @(posedge CLK);
    sync_idx[b] <= v;
    req_rd_bank <= req;
    transition_mode <= mode;
    transition_value <= value;
    update_settings <= 1;
    @(posedge CLK);
    update_settings <= 0;
    @(negedge CLK);
  endtask

  task automatic test_hold_coincident_wrap();
    arm_finite_bank0(16'h0001);

    step_idx(0, 1);
    @(posedge CLK);
    rep[1] <= 16'h0000;
    latch_with_idx(0, 0, 0, params::TRANSITION_MODE_SYNC_IDX, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);

    step_idx(0, 1);
    `ASSERT_EQ(0, stop);
    latch_with_idx(0, 0, 0, params::TRANSITION_MODE_SYNC_IDX, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(0, transition_pending);
  endtask

  task automatic test_gpio_pin_latched_and_coincident_tic();
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 1;
    rep[1] <= 16'hFFFF;
    gpio_in <= {1'b0, 1'b0, 1'b0, 1'b0};
    latch(1, params::TRANSITION_MODE_IMMEDIATE, 0);
    `ASSERT_EQ(1, bank);

    @(posedge CLK);
    rep[0] <= 16'h0001;
    latch(0, params::TRANSITION_MODE_GPIO, 2);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(1, transition_pending);

    @(posedge CLK);
    transition_value <= 1;
    gpio_in[1] <= 1'b1;
    step_idx(0, 1);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(1, transition_pending);

    @(posedge CLK);
    gpio_in[2] <= 1'b1;
    step_idx(0, 2);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[0]);

    @(posedge CLK);
    rep[1] <= 16'h0000;
    latch_with_idx(0, 0, 0, params::TRANSITION_MODE_GPIO, 2);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(1, idx[0]);

    step_idx(0, 1);
    `ASSERT_EQ(2, idx[0]);
    step_idx(0, 2);
    `ASSERT_EQ(0, idx[0]);
    `ASSERT_EQ(0, stop);
    step_idx(0, 0);
    `ASSERT_EQ(1, idx[0]);
    step_idx(0, 1);
    `ASSERT_EQ(2, idx[0]);
    step_idx(0, 2);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);

    @(posedge CLK);
    gpio_in <= {1'b0, 1'b0, 1'b0, 1'b0};
  endtask

  task automatic test_tic_finite_loop_keeps_running_while_other_bank_pending();
    @(posedge CLK);
    sync_idx[0] <= 0;
    sync_idx[1] <= 1;
    rep[1] <= 16'hFFFF;
    gpio_in <= {1'b0, 1'b0, 1'b0, 1'b0};
    latch(1, params::TRANSITION_MODE_IMMEDIATE, 0);
    `ASSERT_EQ(1, bank);

    @(posedge CLK);
    rep[0] <= 16'h0001;
    gpio_in[0] <= 1'b1;
    latch(0, params::TRANSITION_MODE_GPIO, 0);
    `ASSERT_EQ(1, transition_pending);
    step_idx(0, 1);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[0]);

    @(posedge CLK);
    gpio_in[0] <= 1'b0;
    rep[1] <= 16'h0000;
    latch(1, params::TRANSITION_MODE_GPIO, 0);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, transition_pending);

    for (int i = 0; i < 5; i++) begin
      step_idx(0, 16'((i + 2) % 3));
      `ASSERT_EQ(0, bank);
      `ASSERT_EQ(0, stop);
      `ASSERT_EQ(1, transition_pending);
      `ASSERT_EQ((i + 1) % 3, idx[0]);
    end
    step_idx(0, 1);
    `ASSERT_EQ(0, bank);
    `ASSERT_EQ(1, stop);
    `ASSERT_EQ(1, transition_pending);

    @(posedge CLK);
    gpio_in[0] <= 1'b1;
    step_idx(1, 2);
    `ASSERT_EQ(1, bank);
    `ASSERT_EQ(0, stop);
    `ASSERT_EQ(0, transition_pending);
    `ASSERT_EQ(0, idx[1]);

    @(posedge CLK);
    gpio_in <= {1'b0, 1'b0, 1'b0, 1'b0};
  endtask

  initial begin
    update_settings = 0;
    transition_mode = params::TRANSITION_MODE_SYNC_IDX;
    transition_value = '0;
    req_rd_bank = 0;
    sync_idx[0] = 0;
    sync_idx[1] = 0;
    cycle[0] = 3 - 1;
    cycle[1] = 3 - 1;
    rep[0] = 16'hFFFF;
    rep[1] = 16'hFFFF;
    gpio_in = {1'b0, 1'b0, 1'b0, 1'b0};

    @(posedge locked);

    reset();
    test_sync_idx();

    reset();
    test_gpio();

    reset();
    test_sys_time();

    reset();
    test_ext();

    reset();
    test_hold_stopped_finite_bank();

    reset();
    test_hold_running_finite_loop();

    reset();
    test_pending_transition_params_latched();

    reset();
    test_hold_coincident_wrap();

    reset();
    test_gpio_pin_latched_and_coincident_tic();

    reset();
    test_tic_finite_loop_keeps_running_while_other_bank_pending();

    reset();

    $display("OK! sim_swapchain");
    $finish();
  end

endmodule
