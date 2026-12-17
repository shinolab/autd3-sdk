module swapchain (
    input var logic CLK,
    input var logic [57-1:0] SYS_TIME,
    input var logic UPDATE_SETTINGS,
    input var logic REQ_RD_BANK,
    input var logic [8-1:0] TRANSITION_MODE,
    input var logic [64-1:0] TRANSITION_VALUE,
    input var logic [params::NumBanks-1:0][16-1:0] CYCLE,
    input var logic [params::NumBanks-1:0][16-1:0] REP,
    input var logic [16-1:0] SYNC_IDX [params::NumBanks],
    input var logic IDX_UPDATED [params::NumBanks],
    input var logic GPIO_IN [4],
    output var logic STOP,
    output var logic TRANSITION_PENDING,
    output var logic EXT_ACTIVE,
    output var logic BANK,
    output var logic [16-1:0] IDX [params::NumBanks]
);
    localparam int unsigned Latency = 5;

    typedef enum logic [2-1:0] {
        state_t_WAIT_START,
        state_t_FINITE_LOOP,
        state_t_INFINITE_LOOP
    } state_t;

    logic bank;
    logic req_bank;

    logic stop;

    logic ext_mode;
    logic [16-1:0] rep;
    logic [16-1:0] req_rep;

    logic playing_finite;
    logic [16-1:0] loop_cnt;

    logic idx_changed [params::NumBanks];
    logic [16-1:0] idx_old [params::NumBanks];
    logic [16-1:0] tic_idx [params::NumBanks];

    logic signed [58-1:0] time_diff;

    state_t state;

    logic [8-1:0] transition_mode;
    logic [2-1:0] gpio_pin;
    logic target_bank;
    logic transition_fires;
    logic req_idx_tick;
    logic cycle_end;

    logic tic_mode;

    logic [$clog2(Latency + 1)-1:0] addsub_latency;
    logic [57-1:0] transition_time;
    logic [57-1:0] period_start;

    initial begin
        bank = 1'b0;
        stop = 1'b0;
        ext_mode = 1'b0;
        playing_finite = 1'b0;
        state = state_t_INFINITE_LOOP;
        tic_mode = 1'b0;
    end

    always_comb BANK = bank;
    always_comb STOP = stop;
    always_comb TRANSITION_PENDING = state == state_t_WAIT_START;
    always_comb EXT_ACTIVE = ext_mode & (state == state_t_INFINITE_LOOP);
    always_comb target_bank = ((state == state_t_WAIT_START) ? ( req_bank ) : ( bank ));
    always_comb cycle_end = idx_changed[bank]
        && (((tic_mode) ? ( (tic_idx[bank] >= CYCLE[bank]) ) : ( (SYNC_IDX[bank] == '0) )));
    always_comb req_idx_tick = idx_changed[req_bank] || (CYCLE[req_bank] == '0);
    always_comb period_start = {SYS_TIME[56:9], 9'd0};

    `ifdef AUTD3_NATIVE_SIM
    sub57_57_model addsub_diff_time (
        .CLK (CLK),
        .A (period_start),
        .B (transition_time),
        .S (time_diff)
    );
    `else
    sub57_57 addsub_diff_time (
        .CLK (CLK),
        .A (period_start),
        .B (transition_time),
        .S (time_diff)
    );
    `endif

    always_comb begin
        case (transition_mode)
            params::TRANSITION_MODE_SYNC_IDX: transition_fires = req_idx_tick && (SYNC_IDX[req_bank] == '0);
            params::TRANSITION_MODE_SYS_TIME: transition_fires = IDX_UPDATED[req_bank] && (addsub_latency == Latency)
                && (time_diff >= 58'sd0);
            params::TRANSITION_MODE_GPIO: transition_fires = req_idx_tick && GPIO_IN[gpio_pin];
            default: transition_fires = 1'b0;
        endcase
    end

    for (genvar i = 0; i < params::NumBanks; i++) begin :gen_swapchain
        always_ff @ (posedge CLK) begin
            idx_old[i] <= SYNC_IDX[i];
        end
        always_comb idx_changed[i] = idx_old[i] != SYNC_IDX[i];
        always_comb IDX[i] = ((tic_mode) ? ( tic_idx[i] ) : ( idx_old[i] ));
    end

    always @ (posedge CLK) begin
        if (tic_mode && idx_changed[bank]) begin
            tic_idx[bank] <= ((cycle_end) ? ( '0 ) : ( tic_idx[bank] + 1 ));
        end
        if (playing_finite && cycle_end) begin
            if (loop_cnt == rep) begin
                stop <= 1'b1;
            end else begin
                loop_cnt <= loop_cnt + 1;
            end
        end
        if (UPDATE_SETTINGS && (REP[REQ_RD_BANK] == params::RepInfinite)
            && (((TRANSITION_MODE) inside {params::TRANSITION_MODE_IMMEDIATE, params::TRANSITION_MODE_EXT}))) begin
            stop <= 1'b0;
            bank <= REQ_RD_BANK;
            tic_mode <= 1'b0;
            playing_finite <= 1'b0;
            ext_mode <= TRANSITION_MODE == params::TRANSITION_MODE_EXT;
            state <= state_t_INFINITE_LOOP;
        end else if (UPDATE_SETTINGS && (REQ_RD_BANK != target_bank)) begin
            req_rep <= REP[REQ_RD_BANK];
            req_bank <= REQ_RD_BANK;
            transition_mode <= TRANSITION_MODE;
            gpio_pin <= TRANSITION_VALUE[1:0];
            transition_time <= TRANSITION_VALUE[56:0];
            addsub_latency <= '0;
            state <= state_t_WAIT_START;
        end else begin
            case (state)
                state_t_WAIT_START: begin
                    if (addsub_latency != Latency) begin
                        addsub_latency <= addsub_latency + 1;
                    end
                    if (transition_fires) begin
                        stop <= 1'b0;
                        loop_cnt <= '0;
                        rep <= req_rep;
                        playing_finite <= req_rep != params::RepInfinite;
                        ext_mode <= 1'b0;
                        bank <= req_bank;
                        tic_mode <= transition_mode != params::TRANSITION_MODE_SYNC_IDX;
                        tic_idx[req_bank] <= '0;
                        state <= ((req_rep == params::RepInfinite) ? (
                            state_t_INFINITE_LOOP
                        ) : (
                            state_t_FINITE_LOOP
                        ));
                    end
                end
                state_t_INFINITE_LOOP: begin
                    if (ext_mode && cycle_end) begin
                        bank <= ~bank;
                    end
                end
                state_t_FINITE_LOOP: begin
                end
                default: begin
                    state <= state_t_INFINITE_LOOP;
                end
            endcase
        end
    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_swapchain__
    `ifdef __veryl_wavedump_autd3_fpga_test_swapchain__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_swapchain.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif

`ifdef __veryl_test_autd3_fpga_test_swapchain_sys_time_with_timer__
    `ifdef __veryl_wavedump_autd3_fpga_test_swapchain_sys_time_with_timer__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_swapchain_sys_time_with_timer.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
