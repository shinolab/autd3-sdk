module sync_ps_stats (
    input var logic CLK,
    input var settings::sync_ps_status_t STATUS,
    input var logic SNAPSHOT,
    input var logic CLEAR,
    output var logic signed [16-1:0] DIFF_MIN,
    output var logic signed [16-1:0] DIFF_MAX,
    output var logic [16-1:0] DIFF_OUTLIERS,
    output var logic signed [16-1:0] RATE_MIN,
    output var logic signed [16-1:0] RATE_MAX,
    output var logic [16-1:0] FINE_EXITS
);
    localparam logic signed [16-1:0] DiffMinEmpty = 16'sh7FFF;
    localparam logic signed [16-1:0] DiffMaxEmpty = 16'sh8000;

    logic signed [16-1:0] diff_min;

    logic signed [16-1:0] diff_max;

    logic [16-1:0] diff_outliers;

    logic signed [16-1:0] rate_min;

    logic signed [16-1:0] rate_max;

    logic [16-1:0] fine_exits;

    logic fine_prev;

    logic signed [16-1:0] diff_min_hold;

    logic signed [16-1:0] diff_max_hold;

    logic [16-1:0] diff_outliers_hold;

    logic signed [16-1:0] rate_min_hold;

    logic signed [16-1:0] rate_max_hold;

    logic [16-1:0] fine_exits_hold;

    initial begin
        diff_min = DiffMinEmpty;
        diff_max = DiffMaxEmpty;
        diff_outliers = '0;
        rate_min = '0;
        rate_max = '0;
        fine_exits = '0;
        fine_prev = 1'b0;
        diff_min_hold = DiffMinEmpty;
        diff_max_hold = DiffMaxEmpty;
        diff_outliers_hold = '0;
        rate_min_hold = '0;
        rate_max_hold = '0;
        fine_exits_hold = '0;
    end

    always_comb DIFF_MIN = diff_min_hold;
    always_comb DIFF_MAX = diff_max_hold;
    always_comb DIFF_OUTLIERS = diff_outliers_hold;
    always_comb RATE_MIN = rate_min_hold;
    always_comb RATE_MAX = rate_max_hold;
    always_comb FINE_EXITS = fine_exits_hold;

    logic signed [16-1:0] diff;
    always_comb diff = 16'(STATUS.EDGE_DIFF);

    logic signed [16-1:0] diff_min_base;
    logic signed [16-1:0] diff_max_base;
    logic [16-1:0] diff_outliers_base;
    logic signed [16-1:0] rate_min_base;
    logic signed [16-1:0] rate_max_base;
    logic [16-1:0] fine_exits_base;
    always_comb diff_min_base = ((CLEAR) ? ( DiffMinEmpty ) : ( diff_min ));
    always_comb diff_max_base = ((CLEAR) ? ( DiffMaxEmpty ) : ( diff_max ));
    always_comb diff_outliers_base = ((CLEAR) ? ( '0 ) : ( diff_outliers ));
    always_comb rate_min_base = ((CLEAR) ? ( STATUS.RATE ) : ( rate_min ));
    always_comb rate_max_base = ((CLEAR) ? ( STATUS.RATE ) : ( rate_max ));
    always_comb fine_exits_base = ((CLEAR) ? ( '0 ) : ( fine_exits ));

    logic outlier;
    logic fine_exit;
    always_comb outlier = STATUS.EDGE && ((diff > 16'sd1) || (diff < -16'sd1));
    always_comb fine_exit = fine_prev & ~STATUS.FINE;

    always @ (posedge CLK) begin
        fine_prev <= STATUS.FINE;
        diff_min <= ((STATUS.EDGE && (diff < diff_min_base)) ? ( diff ) : ( diff_min_base ));
        diff_max <= ((STATUS.EDGE && (diff > diff_max_base)) ? ( diff ) : ( diff_max_base ));
        diff_outliers <= diff_outliers_base + (16'((outlier && (diff_outliers_base != '1))));
        rate_min <= ((STATUS.RATE < rate_min_base) ? ( STATUS.RATE ) : ( rate_min_base ));
        rate_max <= ((STATUS.RATE > rate_max_base) ? ( STATUS.RATE ) : ( rate_max_base ));
        fine_exits <= fine_exits_base + (16'((fine_exit && (fine_exits_base != '1))));
    end

    always @ (posedge CLK) begin
        if (SNAPSHOT) begin
            diff_min_hold <= diff_min;
            diff_max_hold <= diff_max;
            diff_outliers_hold <= diff_outliers;
            rate_min_hold <= rate_min;
            rate_max_hold <= rate_max;
            fine_exits_hold <= fine_exits;
        end
    end
endmodule
