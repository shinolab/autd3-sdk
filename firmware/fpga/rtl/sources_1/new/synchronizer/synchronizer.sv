module synchronizer (
    input var logic CLK,
    input var settings::sync_settings_t SYNC_SETTINGS,
    input var logic SYNC_IN,
    output var logic [57-1:0] SYS_TIME,
    output var logic SYNC,
    output var logic SKIP_ONE_ASSERT,
    output var logic signed [14-1:0] SYNC_TIME_DIFF,
    output var logic [8-1:0] SYNC_RESYNC_COUNT,
    input var logic PS_ENABLE,
    output var logic PS_FINE,
    output var logic PS_EDGE,
    output var logic signed [14-1:0] PS_EDGE_DIFF
);
    localparam int CycleTicks = params::SyncCycleTicks;
    localparam int HalfCycleTicks = CycleTicks / 2;
    localparam int PhaseWidth = $clog2(CycleTicks + 2);

    localparam int AdjustCntBase = 3125;
    localparam int AdjustCntRange = 4096;
    localparam int AdjustCntOffset = AdjustCntBase - AdjustCntRange / 2;

    localparam int DiffMax = 8191;

    localparam int FineEnter = 1;
    localparam int FineExit = 8;

    logic sync_in;

    logic sync_in_prev;
    logic sync;

    cdc_sync sync_in_cdc (
        .CLK (CLK),
        .D (SYNC_IN),
        .Q (sync_in)
    );

    always_comb sync = ~sync_in_prev & sync_in;
    always_comb SYNC = sync;

    logic [57-1:0] sync_time;

    logic set;

    logic [57-1:0] sys_time;

    logic [PhaseWidth-1:0] phase;

    logic signed [14-1:0] sync_time_diff;

    logic skip_one_assert;

    logic [8-1:0] resync_count;

    logic locked;

    logic fine;

    logic ps_edge;

    logic signed [14-1:0] ps_edge_diff;

    logic [32-1:0] xor_x;

    logic [32-1:0] xor_y;

    logic [32-1:0] xor_z;

    logic [32-1:0] xor_w;
    logic [32-1:0] xor_t;

    logic [13-1:0] adjust_cnt;

    logic [13-1:0] adjust_cnt_cyc;

    initial begin
        sync_in_prev = 1'b0;
        sync_time = '0;
        set = 1'b0;
        sys_time = '0;
        phase = '0;
        sync_time_diff = '0;
        skip_one_assert = 1'b0;
        resync_count = '0;
        locked = 1'b0;
        fine = 1'b0;
        ps_edge = 1'b0;
        ps_edge_diff = '0;
        xor_x = 32'd123456789;
        xor_y = 32'd362436069;
        xor_z = 32'd521288629;
        xor_w = 32'd88675123;
        adjust_cnt = '0;
        adjust_cnt_cyc = 13'(AdjustCntBase);
    end

    always_comb SYS_TIME = sys_time;
    always_comb SKIP_ONE_ASSERT = skip_one_assert;
    always_comb SYNC_TIME_DIFF = sync_time_diff;
    always_comb SYNC_RESYNC_COUNT = resync_count;
    always_comb PS_FINE = fine;
    always_comb PS_EDGE = ps_edge;
    always_comb PS_EDGE_DIFF = ps_edge_diff;

    logic signed [(PhaseWidth + 1)-1:0] edge_diff;
    always_comb edge_diff = ((phase >= PhaseWidth'(HalfCycleTicks)) ? (
        $signed({1'b0, (PhaseWidth'(CycleTicks)) - phase})
    ) : (
        -$signed({1'b0, phase})
    ));

    logic edge_overflow;
    always_comb edge_overflow = (edge_diff > DiffMax) || (edge_diff < -DiffMax);

    logic fine_next;
    always_comb fine_next = PS_ENABLE
        && (((fine) ? (
            ((edge_diff <= FineExit) && (edge_diff >= -FineExit))
        ) : (
            ((edge_diff <= FineEnter) && (edge_diff >= -FineEnter))
        )));

    logic [2-1:0] time_step;
    always_comb begin
        if (sync) begin
            time_step = 2'd1;
        end else if ((adjust_cnt != '0) || (sync_time_diff == '0)) begin
            time_step = 2'd1;
        end else if (sync_time_diff < 14'sd0) begin
            time_step = 2'd0;
        end else begin
            time_step = 2'd2;
        end
    end

    logic [PhaseWidth-1:0] phase_next;
    always_comb phase_next = ((phase + (PhaseWidth'(time_step)) >= PhaseWidth'(CycleTicks)) ? (
        phase + (PhaseWidth'(time_step)) - (PhaseWidth'(CycleTicks))
    ) : (
        phase + (PhaseWidth'(time_step))
    ));

    always @ (posedge CLK) begin
        if (SYNC_SETTINGS.UPDATE) begin
            set <= 1'b1;
            sync_time <= SYNC_SETTINGS.SYNC_TIME[56:0];
        end else if (sync) begin
            set <= 1'b0;
        end
    end

    always @ (posedge CLK) begin
        ps_edge <= 1'b0;
        if (~PS_ENABLE) begin
            fine <= 1'b0;
        end
        if (sync) begin
            skip_one_assert <= 1'b0;
            if (set & ~SYNC_SETTINGS.UPDATE) begin
                sys_time <= sync_time + 1;
                phase <= PhaseWidth'(1);
                sync_time_diff <= '0;
                locked <= 1'b1;
                resync_count <= '0;
            end else begin
                sys_time <= sys_time + 1;
                if (edge_overflow) begin
                    phase <= PhaseWidth'(1);
                    sync_time_diff <= '0;
                    fine <= 1'b0;
                    if (locked && (resync_count != 8'hFF)) begin
                        resync_count <= resync_count + 8'd1;
                    end
                end else begin
                    phase <= phase_next;
                    sync_time_diff <= ((fine_next) ? ( '0 ) : ( 14'(edge_diff) ));
                    fine <= fine_next;
                    ps_edge <= 1'b1;
                    ps_edge_diff <= 14'(edge_diff);
                end
            end
        end else begin
            sys_time <= sys_time + (57'(time_step));
            phase <= phase_next;
            skip_one_assert <= time_step == 2'd2;
            if (time_step == 2'd0) begin
                sync_time_diff <= sync_time_diff + 1;
            end else if (time_step == 2'd2) begin
                sync_time_diff <= sync_time_diff - 1;
            end
        end
    end

    always @ (posedge CLK) begin
        if (adjust_cnt == '0) begin
            xor_t <= xor_x ^ {xor_x[20:0], 11'd0};
        end else if (adjust_cnt == adjust_cnt_cyc) begin
            xor_x <= xor_y;
            xor_y <= xor_z;
            xor_z <= xor_w;
            xor_w <= (xor_w ^ {19'd0, xor_w[31:19]}) ^ (xor_t ^ {8'd0, xor_t[31:8]});
            adjust_cnt_cyc <= {1'b0, xor_w[11:0]} + (13'(AdjustCntOffset));
        end
    end

    always @ (posedge CLK) begin
        adjust_cnt <= ((adjust_cnt == adjust_cnt_cyc) ? ( '0 ) : ( adjust_cnt + 1 ));
    end

    always @ (posedge CLK) begin
        sync_in_prev <= sync_in;
    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_synchronizer__
    `ifdef __veryl_wavedump_autd3_fpga_test_synchronizer__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_synchronizer.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
