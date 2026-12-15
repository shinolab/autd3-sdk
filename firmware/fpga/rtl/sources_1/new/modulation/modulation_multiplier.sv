module modulation_multiplier #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic DIN_VALID,
    input var logic [8-1:0] INTENSITY_IN,
    output var logic [8-1:0] INTENSITY_OUT,
    output var logic DOUT_VALID,
    modulation_bus_if.out_port MOD_BUS,
    input var logic [16-1:0] IDX [params::NumBanks],
    input var logic BANK,
    input var logic STOP,
    output var logic [16-1:0] DEBUG_IDX,
    output var logic DEBUG_BANK
);
    typedef enum logic [3-1:0] {
        state_t_IDLE,
        state_t_WAIT_MOD_LOAD_0,
        state_t_WAIT_MOD_LOAD_1,
        state_t_WAIT_MUL_0,
        state_t_WAIT_MUL_1,
        state_t_RUN
    } state_t;

    logic dout_valid;

    logic [16-1:0] idx;

    logic bank;

    state_t state;

    logic [8-1:0] mod;
    logic [$clog2(DEPTH)-1:0] cnt;
    logic [8-1:0] intensity_buf;
    logic [16-1:0] p;

    initial begin
        dout_valid = 1'b0;
        idx = '0;
        bank = 1'b0;
        state = state_t_IDLE;
    end

    always_comb MOD_BUS.IDX = idx;
    always_comb mod = MOD_BUS.VALUE;
    always_comb MOD_BUS.BANK = bank;

    always_comb INTENSITY_OUT = div_255(p);
    always_comb DOUT_VALID = dout_valid;

    always_comb DEBUG_IDX = idx;
    always_comb DEBUG_BANK = bank;

    delay_fifo #(
        .WIDTH (8),
        .DEPTH (3)
    ) delay_fifo_intensity (
        .CLK (CLK),
        .DIN (INTENSITY_IN),
        .DOUT (intensity_buf)
    );

    `ifdef AUTD3_NATIVE_SIM
    mult_8x8_model mult (
        .CLK (CLK),
        .A (intensity_buf),
        .B (mod),
        .P (p)
    );
    `else
    mult_8x8 mult (
        .CLK (CLK),
        .A (intensity_buf),
        .B (mod),
        .P (p)
    );
    `endif

    always_comb MOD_BUS.RD_EN = state != state_t_IDLE;

    always @ (posedge CLK) begin
        case (state)
            state_t_IDLE: begin
                dout_valid <= 1'b0;
                if (DIN_VALID) begin
                    if (~STOP) begin
                        idx <= IDX[BANK];
                        bank <= BANK;
                    end
                    state <= state_t_WAIT_MOD_LOAD_0;
                end
            end
            state_t_WAIT_MOD_LOAD_0: begin
                state <= state_t_WAIT_MOD_LOAD_1;
            end
            state_t_WAIT_MOD_LOAD_1: begin
                state <= state_t_WAIT_MUL_0;
            end
            state_t_WAIT_MUL_0: begin
                state <= state_t_WAIT_MUL_1;
            end
            state_t_WAIT_MUL_1: begin
                cnt <= '0;
                state <= state_t_RUN;
            end
            state_t_RUN: begin
                cnt <= cnt + 1;
                dout_valid <= 1'b1;
                state <= ((cnt == DEPTH - 1) ? ( state_t_IDLE ) : ( state ));
            end
            default: begin
                state <= state_t_IDLE;
            end
        endcase
    end

    function automatic logic [8-1:0] div_255(
        input var logic [16-1:0] a
    ) ;
        logic [16-1:0] b;
        b = a + {8'd0, a[15:8]} + 16'd1;
        return b[15:8];
    endfunction
endmodule
