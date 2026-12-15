module sync_ps_regs (
    input var logic BUS_CLK,
    input var logic CLK,
    input var logic EN,
    input var logic WE,
    input var logic [8-1:0] ADDR,
    input var logic [16-1:0] DATA_IN,
    output var logic [16-1:0] DATA_OUT,
    output var settings::sync_ps_settings_t SETTINGS,
    input var settings::sync_ps_status_t STATUS,
    input var logic TDC_CLK,
    output var settings::sync_tdc_ctl_t TDC_CTL,
    input var settings::sync_tdc_status_t TDC_STATUS
);
    localparam logic [16-1:0] KpDefault = 16'd64;
    localparam logic [16-1:0] KiDefault = 16'd1024;
    localparam logic [16-1:0] KfDefault = 16'd4096;

    logic ctl_reg;

    logic [16-1:0] kp_reg;

    logic [16-1:0] ki_reg;

    logic [16-1:0] kf_reg;

    logic [4-1:0] write_count;

    logic [4-1:0] write_count_gray;

    logic [16-1:0] rdata;

    logic [4-1:0] stats_cmd;

    logic stats_req;
    logic stats_ack_sync;

    logic [4-1:0] write_count_gray_sync;

    logic [4-1:0] write_count_gray_seen;

    cdc_sync #(
        .WIDTH (4)
    ) write_count_cdc (
        .CLK (CLK),
        .D (write_count_gray),
        .Q (write_count_gray_sync)
    );

    logic update;

    logic enable;

    logic [16-1:0] kp;

    logic [16-1:0] ki;

    logic [16-1:0] kf;

    logic stats_ack;

    logic stats_req_pulse_q;

    logic tdc_sel;

    initial begin
        ctl_reg = 1'b1;
        kp_reg = KpDefault;
        ki_reg = KiDefault;
        kf_reg = KfDefault;
        write_count = '0;
        write_count_gray = '0;
        rdata = '0;
        stats_cmd = '0;
        stats_req = 1'b0;
        write_count_gray_seen = '0;
        update = 1'b0;
        enable = 1'b1;
        kp = KpDefault;
        ki = KiDefault;
        kf = KfDefault;
        stats_ack = 1'b0;
        stats_req_pulse_q = 1'b0;
        tdc_sel = 1'b0;
    end

    always_comb SETTINGS.UPDATE = update;
    always_comb SETTINGS.ENABLE = enable;
    always_comb SETTINGS.KP = kp;
    always_comb SETTINGS.KI = ki;
    always_comb SETTINGS.KF = kf;

    always @ (posedge BUS_CLK) begin
        if (WE & EN) begin
            case (ADDR)
                params::ADDR_SYNC_PS_CTL: begin
                    ctl_reg <= DATA_IN[0];
                end
                params::ADDR_SYNC_PS_KP: begin
                    kp_reg <= DATA_IN;
                end
                params::ADDR_SYNC_PS_KI: begin
                    ki_reg <= DATA_IN;
                end
                params::ADDR_SYNC_PS_KF: begin
                    kf_reg <= DATA_IN;
                end
                params::ADDR_SYNC_PS_STATS_CTL: begin
                    if (stats_req == stats_ack_sync) begin
                        stats_cmd <= DATA_IN[3:0];
                        stats_req <= ~stats_req;
                    end
                end
                default: begin
                end
            endcase
            if (ADDR <= params::ADDR_SYNC_PS_KF) begin
                write_count <= write_count + 4'd1;
            end
        end
        write_count_gray <= write_count ^ {1'b0, write_count[3:1]};
    end

    always @ (posedge CLK) begin
        update <= 1'b0;
        write_count_gray_seen <= write_count_gray_sync;
        if (write_count_gray_sync != write_count_gray_seen) begin
            enable <= ctl_reg;
            kp <= kp_reg;
            ki <= ki_reg;
            kf <= kf_reg;
            update <= 1'b1;
        end
    end

    logic stats_req_pulse;
    logic signed [16-1:0] diff_min;
    logic signed [16-1:0] diff_max;
    logic [16-1:0] diff_outliers;
    logic signed [16-1:0] rate_min;
    logic signed [16-1:0] rate_max;
    logic [16-1:0] fine_exits;

    cdc_toggle stats_req_cdc (
        .CLK (CLK),
        .TOGGLE (stats_req),
        .PULSE (stats_req_pulse)
    );

    always @ (posedge CLK) begin
        stats_req_pulse_q <= stats_req_pulse;
        if (stats_req_pulse_q) begin
            stats_ack <= ~stats_ack;
        end
    end

    cdc_sync stats_ack_cdc (
        .CLK (BUS_CLK),
        .D (stats_ack),
        .Q (stats_ack_sync)
    );

    sync_ps_stats sync_ps_stats_0 (
        .CLK (CLK),
        .STATUS (STATUS),
        .SNAPSHOT (stats_req_pulse & stats_cmd[0]),
        .CLEAR (stats_req_pulse & stats_cmd[1]),
        .DIFF_MIN (diff_min),
        .DIFF_MAX (diff_max),
        .DIFF_OUTLIERS (diff_outliers),
        .RATE_MIN (rate_min),
        .RATE_MAX (rate_max),
        .FINE_EXITS (fine_exits)
    );

    always_comb TDC_CTL.START = stats_req_pulse & stats_cmd[2];
    always_comb TDC_CTL.SOURCE = stats_cmd[3];

    logic [2-1:0] tdc_flags_sync;

    cdc_sync #(
        .WIDTH (2)
    ) tdc_flags_cdc (
        .CLK (BUS_CLK),
        .D ({TDC_STATUS.LOCKED, TDC_STATUS.CAPTURING}),
        .Q (tdc_flags_sync)
    );

    (* ram_style = "block" *)
    logic [16-1:0] tdc_buf [128];
    logic [16-1:0] tdc_rdata;

    always_ff @ (posedge TDC_CLK) begin
        if (TDC_STATUS.WE) begin
            tdc_buf[TDC_STATUS.ADDR] <= TDC_STATUS.DATA;
        end
    end

    always @ (posedge BUS_CLK) begin
        if (EN) begin
            tdc_rdata <= tdc_buf[ADDR[6:0]];
            tdc_sel <= ADDR[7];
        end
    end

    always_comb DATA_OUT = ((tdc_sel) ? ( tdc_rdata ) : ( rdata ));

    always @ (posedge BUS_CLK) begin
        if (EN) begin
            case (ADDR)
                params::ADDR_SYNC_PS_CTL: rdata <= {15'd0, ctl_reg};
                params::ADDR_SYNC_PS_KP: rdata <= kp_reg;
                params::ADDR_SYNC_PS_KI: rdata <= ki_reg;
                params::ADDR_SYNC_PS_KF: rdata <= kf_reg;
                params::ADDR_SYNC_PS_STATS_CTL: rdata <= {13'd0, tdc_flags_sync, stats_req ^ stats_ack_sync};
                params::ADDR_SYNC_PS_DIFF_MIN: rdata <= diff_min;
                params::ADDR_SYNC_PS_DIFF_MAX: rdata <= diff_max;
                params::ADDR_SYNC_PS_DIFF_OUTLIERS: rdata <= diff_outliers;
                params::ADDR_SYNC_PS_RATE_MIN: rdata <= rate_min;
                params::ADDR_SYNC_PS_RATE_MAX: rdata <= rate_max;
                params::ADDR_SYNC_PS_FINE_EXITS: rdata <= fine_exits;
                default: rdata <= 16'd0;
            endcase
        end
    end

endmodule
