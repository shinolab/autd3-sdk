module swapchain_timer (
    input var logic CLK,
    input var logic UPDATE_SETTINGS_IN,
    input var logic [57-1:0] SYS_TIME,
    input var logic [params::NumBanks-1:0][16-1:0] CYCLE,
    input var logic [params::NumBanks-1:0][16-1:0] FREQ_DIV,
    output var logic [16-1:0] IDX [params::NumBanks],
    output var logic IDX_UPDATED [params::NumBanks],
    output var logic UPDATE_SETTINGS_OUT
);
    typedef enum logic {
        state_t_IDLE,
        state_t_LOAD
    } state_t;

    logic update_settings;

    logic update_pending;

    state_t state;

    logic marker;

    logic [48-1:0] period_prev;

    logic marker_captured;

    logic load_settings;
    logic [48-1:0] period;
    logic kick;
    logic idx_dout_valid [params::NumBanks];
    logic out_marker [params::NumBanks];

    initial begin
        update_settings = 1'b0;
        update_pending = 1'b0;
        state = state_t_IDLE;
        marker = 1'b0;
        period_prev = '0;
        marker_captured = 1'b0;
    end

    always_comb load_settings = (state == state_t_IDLE) & (UPDATE_SETTINGS_IN | update_pending);

    always @ (posedge CLK) begin
        if (load_settings) begin
            marker <= ~marker;
        end
    end

    always_comb period = SYS_TIME[56:9];
    always_comb kick = period != period_prev;
    always @ (posedge CLK) begin
        period_prev <= period;
    end

    always_comb UPDATE_SETTINGS_OUT = update_settings;

    for (genvar i = 0; i < params::NumBanks; i++) begin :gen_swapchain_timer_idx
        logic [16-1:0] freq_div;
        logic [17-1:0] cycle;
        logic [72-1:0] cnt_dout;
        logic [72-1:0] idx_dout;
        logic cnt_marker;
        logic cnt_dout_valid;

        logic cnt_req;
        logic cnt_tready;
        logic [48-1:0] quo_held;
        logic marker_held;

        logic idx_req;
        logic idx_tready;

        logic [16-1:0] idx;

        logic idx_updated;

        initial begin
            cnt_req = 1'b0;
            idx_req = 1'b0;
            idx = '0;
            idx_updated = 1'b0;
        end

        always_comb IDX[i] = idx;
        always_comb IDX_UPDATED[i] = idx_updated;

        always @ (posedge CLK) begin
            idx <= ((idx_dout_valid[i]) ? ( idx_dout[15:0] ) : ( idx ));
            idx_updated <= idx_dout_valid[i];
            if (load_settings) begin
                freq_div <= FREQ_DIV[i];
                cycle <= CYCLE[i] + 1;
            end
        end

        always @ (posedge CLK) begin
            if (kick) begin
                cnt_req <= 1'b1;
            end else if (cnt_req & cnt_tready) begin
                cnt_req <= 1'b0;
            end
        end

        always @ (posedge CLK) begin
            if (cnt_dout_valid) begin
                quo_held <= cnt_dout[71:24];
                marker_held <= cnt_marker;
                idx_req <= 1'b1;
            end else if (idx_req & idx_tready) begin
                idx_req <= 1'b0;
            end
        end

        `ifdef AUTD3_NATIVE_SIM
        div_48_24_model div_cnt (
            .s_axis_dividend_tdata (period),
            .s_axis_dividend_tvalid (cnt_req),
            .s_axis_dividend_tuser (marker),
            .s_axis_dividend_tready (cnt_tready),
            .s_axis_divisor_tdata ({8'd0, freq_div}),
            .s_axis_divisor_tvalid (1'b1),
            .s_axis_divisor_tready (),
            .aclk (CLK),
            .m_axis_dout_tdata (cnt_dout),
            .m_axis_dout_tuser (cnt_marker),
            .m_axis_dout_tvalid (cnt_dout_valid)
        );
        `else
        div_48_24 div_cnt (
            .s_axis_dividend_tdata (period),
            .s_axis_dividend_tvalid (cnt_req),
            .s_axis_dividend_tuser (marker),
            .s_axis_dividend_tready (cnt_tready),
            .s_axis_divisor_tdata ({8'd0, freq_div}),
            .s_axis_divisor_tvalid (1'b1),
            .s_axis_divisor_tready (),
            .aclk (CLK),
            .m_axis_dout_tdata (cnt_dout),
            .m_axis_dout_tuser (cnt_marker),
            .m_axis_dout_tvalid (cnt_dout_valid)
        );
        `endif

        `ifdef AUTD3_NATIVE_SIM
        div_48_24_model div_idx (
            .s_axis_dividend_tdata (quo_held),
            .s_axis_dividend_tvalid (idx_req),
            .s_axis_dividend_tuser (marker_held),
            .s_axis_dividend_tready (idx_tready),
            .s_axis_divisor_tdata ({7'd0, cycle}),
            .s_axis_divisor_tvalid (1'b1),
            .s_axis_divisor_tready (),
            .aclk (CLK),
            .m_axis_dout_tdata (idx_dout),
            .m_axis_dout_tuser (out_marker[i]),
            .m_axis_dout_tvalid (idx_dout_valid[i])
        );
        `else
        div_48_24 div_idx (
            .s_axis_dividend_tdata (quo_held),
            .s_axis_dividend_tvalid (idx_req),
            .s_axis_dividend_tuser (marker_held),
            .s_axis_dividend_tready (idx_tready),
            .s_axis_divisor_tdata ({7'd0, cycle}),
            .s_axis_divisor_tvalid (1'b1),
            .s_axis_divisor_tready (),
            .aclk (CLK),
            .m_axis_dout_tdata (idx_dout),
            .m_axis_dout_tuser (out_marker[i]),
            .m_axis_dout_tvalid (idx_dout_valid[i])
        );
        `endif
    end

    always @ (posedge CLK) begin
        case (state)
            state_t_IDLE: begin
                update_settings <= 1'b0;
                if (UPDATE_SETTINGS_IN | update_pending) begin
                    update_pending <= 1'b0;
                    state <= state_t_LOAD;
                end
            end
            state_t_LOAD: begin
                update_pending <= update_pending | UPDATE_SETTINGS_IN;
                if (idx_dout_valid[0] && (out_marker[0] != marker_captured)) begin
                    marker_captured <= out_marker[0];
                    update_settings <= 1'b1;
                    state <= state_t_IDLE;
                end
            end
            default: begin
                state <= state_t_IDLE;
            end
        endcase
    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_swapchain_timer__
    `ifdef __veryl_wavedump_autd3_fpga_test_swapchain_timer__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_swapchain_timer.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_swapchain_timer_normal__
    `ifdef __veryl_wavedump_autd3_fpga_test_swapchain_timer_normal__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_swapchain_timer_normal.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_swapchain_timer_pending__
    `ifdef __veryl_wavedump_autd3_fpga_test_swapchain_timer_pending__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_swapchain_timer_pending.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
