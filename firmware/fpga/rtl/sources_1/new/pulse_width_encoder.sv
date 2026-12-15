module pulse_width_encoder #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    pwe_table_bus_if.out_port PWE_TABLE_BUS,
    input var logic FAILSAFE,
    input var logic DIN_VALID,
    input var logic [8-1:0] INTENSITY_IN,
    input var logic [8-1:0] PHASE_IN,
    output var logic [9-1:0] PULSE_WIDTH_OUT,
    output var logic [8-1:0] PHASE_OUT,
    output var logic DOUT_VALID
);
    typedef enum logic {
        state_t_WAITING,
        state_t_RUN
    } state_t;

    logic dout_valid;
    logic [$clog2(DEPTH)-1:0] cnt;

    state_t state;

    initial begin
        state = state_t_WAITING;
    end

    delay_fifo #(
        .WIDTH (8),
        .DEPTH (2)
    ) phase_fifo (
        .CLK (CLK),
        .DIN (PHASE_IN),
        .DOUT (PHASE_OUT)
    );

    always_comb PWE_TABLE_BUS.IDX = INTENSITY_IN;
    always_comb PWE_TABLE_BUS.RD_EN = DIN_VALID | (state == state_t_RUN);

    always_comb PULSE_WIDTH_OUT = ((FAILSAFE) ? ( 9'd0 ) : ( PWE_TABLE_BUS.VALUE ));
    always_comb DOUT_VALID = dout_valid;

    always @ (posedge CLK) begin
        case (state)
            state_t_WAITING: begin
                dout_valid <= 1'b0;
                if (DIN_VALID) begin
                    cnt <= 0;
                    state <= state_t_RUN;
                end
            end
            state_t_RUN: begin
                cnt <= cnt + 1;
                dout_valid <= 1'b1;
                state <= ((cnt == DEPTH - 1) ? ( state_t_WAITING ) : ( state ));
            end
        endcase
    end
endmodule

`ifdef __veryl_test_autd3_fpga_test_pulse_width_encoder__
    `ifdef __veryl_wavedump_autd3_fpga_test_pulse_width_encoder__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_pulse_width_encoder.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
