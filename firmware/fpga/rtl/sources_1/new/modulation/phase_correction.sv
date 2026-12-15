module phase_correction #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    phase_corr_bus_if.out_port PHASE_CORR_BUS,
    input var logic DIN_VALID,
    input var logic [8-1:0] PHASE_IN,
    output var logic [8-1:0] PHASE_OUT
);
    typedef enum logic [3-1:0] {
        state_t_IDLE,
        state_t_WAIT_BRAM_0,
        state_t_WAIT_BRAM_1,
        state_t_WAIT_ADD_0,
        state_t_WAIT_ADD_1,
        state_t_RUN
    } state_t;

    logic [8-1:0] addr;
    logic [8-1:0] dout;
    logic [8-1:0] phase_in;
    logic [8-1:0] phase_out;

    state_t state;

    initial begin
        state = state_t_IDLE;
    end

    delay_fifo #(
        .WIDTH (8),
        .DEPTH (3)
    ) phase_in_fifo (
        .CLK (CLK),
        .DIN (PHASE_IN),
        .DOUT (phase_in)
    );

    delay_fifo #(
        .WIDTH (8),
        .DEPTH (1)
    ) phase_out_fifo (
        .CLK (CLK),
        .DIN (phase_out),
        .DOUT (PHASE_OUT)
    );

    addsub #(
        .WIDTH (8)
    ) addsub_0 (
        .CLK (CLK),
        .A (phase_in),
        .B (dout),
        .ADD (1'b1),
        .S (phase_out)
    );

    always_comb PHASE_CORR_BUS.IDX = addr;
    always_comb PHASE_CORR_BUS.RD_EN = state != state_t_IDLE;
    always_comb dout = PHASE_CORR_BUS.VALUE;

    always @ (posedge CLK) begin
        case (state)
            state_t_IDLE: begin
                if (DIN_VALID) begin
                    addr <= 0;
                    state <= state_t_WAIT_BRAM_0;
                end
            end
            state_t_WAIT_BRAM_0: begin
                addr <= addr + 1;
                state <= state_t_WAIT_BRAM_1;
            end
            state_t_WAIT_BRAM_1: begin
                addr <= addr + 1;
                state <= state_t_WAIT_ADD_0;
            end
            state_t_WAIT_ADD_0: begin
                addr <= addr + 1;
                state <= state_t_WAIT_ADD_1;
            end
            state_t_WAIT_ADD_1: begin
                addr <= addr + 1;
                state <= state_t_RUN;
            end
            state_t_RUN: begin
                addr <= addr + 1;
                state <= ((addr == DEPTH - 1 + 4) ? ( state_t_IDLE ) : ( state ));
            end
            default: begin
            end
        endcase
    end
endmodule
