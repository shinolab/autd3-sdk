`timescale 1ns / 1ps
`default_nettype none
module sync_ps_regs (
    input wire BUS_CLK,
    input wire CLK,
    input wire EN,
    input wire WE,
    input wire [7:0] ADDR,
    input wire [15:0] DATA_IN,
    output var [15:0] DATA_OUT,
    output var settings::sync_ps_settings_t SETTINGS,
    input wire settings::sync_ps_status_t STATUS,
    input wire TDC_CLK,
    output var settings::sync_tdc_ctl_t TDC_CTL,
    input wire settings::sync_tdc_status_t TDC_STATUS
);

  import params::*;

  localparam logic [15:0] KpDefault = 16'd64;
  localparam logic [15:0] KiDefault = 16'd1024;
  localparam logic [15:0] KfDefault = 16'd4096;

  logic ctl_reg = 1'b1;
  logic [15:0] kp_reg = KpDefault;
  logic [15:0] ki_reg = KiDefault;
  logic [15:0] kf_reg = KfDefault;
  logic [9:0] carrier_n_reg = 10'd512;
  logic [3:0] write_count = '0;
  logic [3:0] write_count_gray = '0;
  logic [15:0] rdata = '0;
  logic [3:0] stats_cmd = '0;
  logic stats_req = 1'b0;
  logic stats_ack_sync;

  logic [3:0] write_count_gray_sync;
  logic [3:0] write_count_gray_seen = '0;

  cdc_sync #(
      .WIDTH(4)
  ) write_count_cdc (
      .CLK(CLK),
      .D  (write_count_gray),
      .Q  (write_count_gray_sync)
  );

  logic update = 1'b0;
  logic enable = 1'b1;
  logic [15:0] kp = KpDefault;
  logic [15:0] ki = KiDefault;
  logic [15:0] kf = KfDefault;
  logic [9:0] carrier_n = 10'd512;

  assign SETTINGS.UPDATE = update;
  assign SETTINGS.ENABLE = enable;
  assign SETTINGS.KP = kp;
  assign SETTINGS.KI = ki;
  assign SETTINGS.KF = kf;
  assign SETTINGS.CARRIER_N = carrier_n;

  always_ff @(posedge BUS_CLK) begin
    if (WE & EN) begin
      case (ADDR)
        ADDR_SYNC_PS_CTL: ctl_reg <= DATA_IN[0];
        ADDR_SYNC_PS_KP: kp_reg <= DATA_IN;
        ADDR_SYNC_PS_KI: ki_reg <= DATA_IN;
        ADDR_SYNC_PS_KF: kf_reg <= DATA_IN;
        ADDR_SYNC_PS_CARRIER_N: carrier_n_reg <= DATA_IN[9:0];
        ADDR_SYNC_PS_STATS_CTL: begin
          if (stats_req == stats_ack_sync) begin
            stats_cmd <= DATA_IN[3:0];
            stats_req <= ~stats_req;
          end
        end
        default: begin
        end
      endcase
      if ((ADDR <= ADDR_SYNC_PS_KF) | (ADDR == ADDR_SYNC_PS_CARRIER_N)) write_count <= write_count + 4'd1;
    end
    write_count_gray <= write_count ^ {1'b0, write_count[3:1]};
  end

  always_ff @(posedge CLK) begin
    update <= 1'b0;
    write_count_gray_seen <= write_count_gray_sync;
    if (write_count_gray_sync != write_count_gray_seen) begin
      enable <= ctl_reg;
      kp <= kp_reg;
      ki <= ki_reg;
      kf <= kf_reg;
      carrier_n <= carrier_n_reg;
      update <= 1'b1;
    end
  end

  logic stats_req_pulse;
  logic stats_ack = 1'b0;
  logic signed [15:0] diff_min;
  logic signed [15:0] diff_max;
  logic [15:0] diff_outliers;
  logic signed [15:0] rate_min;
  logic signed [15:0] rate_max;
  logic [15:0] fine_exits;

  cdc_toggle stats_req_cdc (
      .CLK(CLK),
      .TOGGLE(stats_req),
      .PULSE(stats_req_pulse)
  );

  logic stats_req_pulse_q = 1'b0;

  always_ff @(posedge CLK) begin
    stats_req_pulse_q <= stats_req_pulse;
    if (stats_req_pulse_q) stats_ack <= ~stats_ack;
  end

  cdc_sync stats_ack_cdc (
      .CLK(BUS_CLK),
      .D  (stats_ack),
      .Q  (stats_ack_sync)
  );

  sync_ps_stats sync_ps_stats (
      .CLK(CLK),
      .STATUS(STATUS),
      .SNAPSHOT(stats_req_pulse & stats_cmd[0]),
      .CLEAR(stats_req_pulse & stats_cmd[1]),
      .DIFF_MIN(diff_min),
      .DIFF_MAX(diff_max),
      .DIFF_OUTLIERS(diff_outliers),
      .RATE_MIN(rate_min),
      .RATE_MAX(rate_max),
      .FINE_EXITS(fine_exits)
  );

  assign TDC_CTL.START  = stats_req_pulse & stats_cmd[2];
  assign TDC_CTL.SOURCE = stats_cmd[3];

  logic [1:0] tdc_flags_sync;
  cdc_sync #(
      .WIDTH(2)
  ) tdc_flags_cdc (
      .CLK(BUS_CLK),
      .D  ({TDC_STATUS.LOCKED, TDC_STATUS.CAPTURING}),
      .Q  (tdc_flags_sync)
  );

  (* ram_style = "block" *) logic [15:0] tdc_buf[128];
  logic [15:0] tdc_rdata;
  logic tdc_sel = 1'b0;

  always_ff @(posedge TDC_CLK) if (TDC_STATUS.WE) tdc_buf[TDC_STATUS.ADDR] <= TDC_STATUS.DATA;

  always_ff @(posedge BUS_CLK) begin
    if (EN) begin
      tdc_rdata <= tdc_buf[ADDR[6:0]];
      tdc_sel   <= ADDR[7];
    end
  end

  assign DATA_OUT = tdc_sel ? tdc_rdata : rdata;

  always_ff @(posedge BUS_CLK) begin
    if (EN) begin
      case (ADDR)
        ADDR_SYNC_PS_CTL: rdata <= {15'd0, ctl_reg};
        ADDR_SYNC_PS_KP: rdata <= kp_reg;
        ADDR_SYNC_PS_KI: rdata <= ki_reg;
        ADDR_SYNC_PS_KF: rdata <= kf_reg;
        ADDR_SYNC_PS_STATS_CTL: rdata <= {13'd0, tdc_flags_sync, stats_req ^ stats_ack_sync};
        ADDR_SYNC_PS_DIFF_MIN: rdata <= diff_min;
        ADDR_SYNC_PS_DIFF_MAX: rdata <= diff_max;
        ADDR_SYNC_PS_DIFF_OUTLIERS: rdata <= diff_outliers;
        ADDR_SYNC_PS_RATE_MIN: rdata <= rate_min;
        ADDR_SYNC_PS_RATE_MAX: rdata <= rate_max;
        ADDR_SYNC_PS_FINE_EXITS: rdata <= fine_exits;
        ADDR_SYNC_PS_CARRIER_N: rdata <= {6'd0, carrier_n_reg};
        default: rdata <= 16'd0;
      endcase
    end
  end

endmodule
`default_nettype wire
