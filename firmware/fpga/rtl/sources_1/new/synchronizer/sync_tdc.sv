module sync_tdc (
    input var logic CLK,
    input var logic BUS_CLK,
    input var logic RESET,
    input var logic SYNC_IN,
    input var settings::sync_tdc_ctl_t CTL,
    output var logic TDC_CLK,
    output var settings::sync_tdc_status_t STATUS
);
    localparam int unsigned Carry4s = 128;
    localparam int unsigned Taps = Carry4s * 4;
    localparam int unsigned Words = Taps / 16;
    localparam int unsigned Entries = 128;
    localparam int unsigned SettleCycles = 8;

    logic pll_fb;
    logic pll_fb_buf;
    logic pll_out;
    logic tdc_clk;
    logic locked;

    PLLE2_BASE #(
        .CLKIN1_PERIOD (48.828),
        .CLKFBOUT_MULT (50),
        .DIVCLK_DIVIDE (1),
        .CLKOUT0_DIVIDE (5)
    ) pll (
        .CLKIN1 (CLK),
        .CLKFBIN (pll_fb_buf),
        .CLKFBOUT (pll_fb),
        .CLKOUT0 (pll_out),
        .CLKOUT1 (),
        .CLKOUT2 (),
        .CLKOUT3 (),
        .CLKOUT4 (),
        .CLKOUT5 (),
        .LOCKED (locked),
        .PWRDWN (1'b0),
        .RST (RESET)
    );

    BUFG pll_fb_bufg (
        .I (pll_fb),
        .O (pll_fb_buf)
    );

    BUFG tdc_clk_bufg (
        .I (pll_out),
        .O (tdc_clk)
    );

    always_comb TDC_CLK = tdc_clk;

    logic calib;

    always @ (posedge BUS_CLK) begin
        calib <= ~calib;
    end

    logic source_clk;

    logic [8-1:0] start_count;

    logic [8-1:0] done_count;

    logic [8-1:0] done_count_seen;

    logic clk_phase;

    always @ (posedge CLK) begin
        clk_phase <= ~clk_phase;
        done_count_seen <= done_count;
        if (CTL.START) begin
            source_clk <= CTL.SOURCE;
            start_count <= start_count + 8'd1;
        end
    end

    logic source;
    logic chain_in;

    always_comb chain_in = ((source) ? ( calib ) : ( SYNC_IN ));

    logic [Taps-1:0] taps;
    for (genvar i = 0; i < Carry4s; i++) begin :gen_chain
        if (i == 0) begin :gen_head
            (* DONT_TOUCH = "TRUE" *)
            CARRY4 carry4 (
                .CO (taps[3:0]),
                .O (),
                .CI (1'b0),
                .CYINIT (chain_in),
                .DI (4'b0000),
                .S (4'b1111)
            );
        end else begin :gen_link
            (* DONT_TOUCH = "TRUE" *)
            CARRY4 carry4 (
                .CO (taps[i*(4)+:(4)]),
                .O (),
                .CI (taps[4 * i - 1]),
                .CYINIT (1'b0),
                .DI (4'b0000),
                .S (4'b1111)
            );
        end
    end

    (* DONT_TOUCH = "TRUE" *)

    logic [Taps-1:0] taps_meta;

    logic [Taps-1:0] taps_q;

    logic tap_head_prev;
    logic hit;
    always_comb hit = taps_q[0] & ~tap_head_prev;

    logic clk_phase_seen;

    logic clk_phase_prev;

    logic [4-1:0] slot;

    logic [8-1:0] start_seen;

    logic [8-1:0] start_prev;
    logic locked_tdc;

    cdc_sync locked_cdc (
        .CLK (tdc_clk),
        .D (locked),
        .Q (locked_tdc)
    );

    typedef enum logic [3-1:0] {
        state_t_IDLE,
        state_t_SETTLE,
        state_t_WAIT_HIT,
        state_t_COUNT,
        state_t_DRAIN,
        state_t_STORE
    } state_t;

    state_t state;

    logic [Taps-1:0] held;

    logic [4-1:0] held_slot;

    logic [5-1:0] word;

    logic [5-1:0] word_ones;

    logic [10-1:0] ones;

    logic [7-1:0] entry;

    logic we;

    logic [7-1:0] waddr;

    logic [16-1:0] wdata;

    initial begin
        calib = 1'b0;
        source_clk = 1'b0;
        start_count = '0;
        done_count = '0;
        done_count_seen = '0;
        clk_phase = 1'b0;
        source = 1'b0;
        taps_meta = '0;
        taps_q = '0;
        tap_head_prev = 1'b0;
        clk_phase_seen = 1'b0;
        clk_phase_prev = 1'b0;
        slot = '0;
        start_seen = '0;
        start_prev = '0;
        state = state_t_IDLE;
        held = '0;
        held_slot = '0;
        word = '0;
        word_ones = '0;
        ones = '0;
        entry = '0;
        we = 1'b0;
        waddr = '0;
        wdata = '0;
    end

    always_comb STATUS.CAPTURING = start_count != done_count_seen;
    always_comb STATUS.LOCKED = locked;

    always_comb STATUS.WE = we;
    always_comb STATUS.ADDR = waddr;
    always_comb STATUS.DATA = wdata;

    function automatic logic [5-1:0] popcount16(
        input var logic [16-1:0] v
    ) ;
        logic [5-1:0] n;
        n = '0;
        for (int i = 0; i < 16; i++) begin
            n = n + (5'(v[i]));
        end
        return n;
    endfunction

    always @ (posedge tdc_clk) begin
        taps_meta <= taps;
        taps_q <= taps_meta;
        tap_head_prev <= taps_q[0];
        clk_phase_seen <= clk_phase;
        clk_phase_prev <= clk_phase_seen;
        slot <= ((clk_phase_seen != clk_phase_prev) ? ( 4'd0 ) : ( slot + 4'd1 ));
        start_seen <= start_count;
        start_prev <= start_seen;
        word_ones <= popcount16(held[15:0]);
        we <= 1'b0;
        if (!locked_tdc) begin
            source <= 1'b0;
            state <= state_t_IDLE;
        end else if (start_seen != start_prev) begin
            source <= source_clk;
            entry <= '0;
            word <= '0;
            state <= state_t_SETTLE;
        end else begin
            case (state)
                state_t_IDLE: begin
                end
                state_t_SETTLE: begin
                    word <= word + 5'd1;
                    if (word == 5'((SettleCycles - 1))) begin
                        state <= state_t_WAIT_HIT;
                    end
                end
                state_t_WAIT_HIT: begin
                    if (hit) begin
                        held <= taps_q;
                        held_slot <= slot;
                        ones <= '0;
                        word <= '0;
                        state <= state_t_COUNT;
                    end
                end
                state_t_COUNT: begin
                    held <= {16'd0, held[Taps - 1:16]};
                    if (word != '0) begin
                        ones <= ones + (10'(word_ones));
                    end
                    word <= word + 5'd1;
                    if (word == 5'((Words - 1))) begin
                        state <= state_t_DRAIN;
                    end
                end
                state_t_DRAIN: begin
                    ones <= ones + (10'(word_ones));
                    state <= state_t_STORE;
                end
                state_t_STORE: begin
                    we <= 1'b1;
                    waddr <= entry;
                    wdata <= {2'b00, held_slot, ones};
                    entry <= entry + 7'd1;
                    if (entry == 7'((Entries - 1))) begin
                        done_count <= start_seen;
                        source <= 1'b0;
                        state <= state_t_IDLE;
                    end else begin
                        state <= state_t_WAIT_HIT;
                    end
                end
                default: begin
                    state <= state_t_IDLE;
                end
            endcase
        end
    end

endmodule
