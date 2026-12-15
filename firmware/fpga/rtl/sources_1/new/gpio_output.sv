module gpio_output #(
    parameter int DEPTH = 249
) (
    input var logic CLK,
    input var settings::debug_settings_t DEBUG_SETTINGS,
    input var logic [9-1:0] TIME_CNT,
    input var logic [57-1:0] SYS_TIME,
    input var logic signed [14-1:0] SYNC_TIME_DIFF,
    input var logic PWM_OUT [DEPTH],
    input var logic THERMO,
    input var logic FORCE_FAN,
    input var logic SYNC,
    input var logic SYNC_IN_RAW,
    input var logic PATTERN_BANK,
    input var logic MOD_BANK,
    input var logic [16-1:0] PATTERN_IDX,
    input var logic [16-1:0] MOD_IDX,
    input var logic [16-1:0] PATTERN_CYCLE,
    output var logic GPIO_OUT [4]
);

    logic [4-1:0][64-1:0] debug_value;
    logic gpio_out [4];

    logic sync_raw_sel [4];

    initial begin
        debug_value = {4{{params::GPIO_O_TYPE_NONE, 56'd0}}};
        sync_raw_sel = '{4{1'b0}};
    end

    for (genvar i = 0; i < 4; i++) begin :gen_out
        always_comb GPIO_OUT[i] = ((sync_raw_sel[i]) ? ( SYNC_IN_RAW ) : ( gpio_out[i] ));
    end

    always @ (posedge CLK) begin
        if (DEBUG_SETTINGS.UPDATE) begin
            debug_value <= DEBUG_SETTINGS.VALUE;
        end
        for (int i = 0; i < 4; i++) begin
            sync_raw_sel[i] <= debug_value[i][63:56] == params::GPIO_O_TYPE_SYNC_RAW;
            gpio_out[i] <= debug_signal(debug_value[i][63:56], debug_value[i][55:0]);
        end
    end

    function automatic logic debug_signal(
        input var logic [8-1:0] o_type,
        input var logic [56-1:0] value
    ) ;
        case (o_type)
            params::GPIO_O_TYPE_BASE_SIG: return TIME_CNT[8] == 1'b0;
            params::GPIO_O_TYPE_THERMO: return THERMO;
            params::GPIO_O_TYPE_FORCE_FAN: return FORCE_FAN;
            params::GPIO_O_TYPE_SYNC: return SYNC;
            params::GPIO_O_TYPE_MOD_BANK: return MOD_BANK;
            params::GPIO_O_TYPE_MOD_IDX: return MOD_IDX == value[15:0];
            params::GPIO_O_TYPE_PATTERN_BANK: return PATTERN_BANK;
            params::GPIO_O_TYPE_PATTERN_IDX: return PATTERN_IDX == value[15:0];
            params::GPIO_O_TYPE_IS_STM_MODE: return PATTERN_CYCLE != '0;
            params::GPIO_O_TYPE_SYS_TIME_EQ: return SYS_TIME[56:9] == value[47:0];
            params::GPIO_O_TYPE_SYNC_DIFF: return SYNC_TIME_DIFF != 14'sd0;
            params::GPIO_O_TYPE_PWM_OUT: return PWM_OUT[((value[7:0] < 8'(DEPTH)) ? (
                value[7:0]
            ) : (
                8'((DEPTH - 1))
            ))];
            params::GPIO_O_TYPE_DIRECT: return value[0];
            default: return 1'b0;
        endcase
    endfunction
endmodule

`ifdef __veryl_test_autd3_fpga_test_gpio_output__
    `ifdef __veryl_wavedump_autd3_fpga_test_gpio_output__
        module __veryl_wavedump;
            initial begin
                $dumpfile("test_gpio_output.vcd");
                $dumpvars();
            end
        endmodule
    `endif

`endif
