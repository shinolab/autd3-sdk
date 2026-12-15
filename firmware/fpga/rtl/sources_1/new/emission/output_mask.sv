module output_mask #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic [256-1:0] MASK_VALUE,
    input var logic DIN_VALID,
    input var logic [8-1:0] INTENSITY_IN,
    output var logic [8-1:0] INTENSITY_OUT,
    input var logic [8-1:0] PHASE_IN,
    output var logic [8-1:0] PHASE_OUT,
    output var logic DOUT_VALID
);
    typedef enum logic {
        state_t_IDLE,
        state_t_RUN
    } state_t;

    logic [8-1:0] cnt;
    logic [8-1:0] intensity_in;
    logic [8-1:0] intensity_out;

    state_t state;

    initial begin
        state = state_t_IDLE;
    end

    always_comb INTENSITY_OUT = intensity_out;

    delay_fifo #(
        .WIDTH (8),
        .DEPTH (2)
    ) phase_out_fifo (
        .CLK (CLK),
        .DIN (PHASE_IN),
        .DOUT (PHASE_OUT)
    );

    delay_fifo #(
        .WIDTH (1),
        .DEPTH (2)
    ) dout_valid_fifo (
        .CLK (CLK),
        .DIN (DIN_VALID),
        .DOUT (DOUT_VALID)
    );

    always @ (posedge CLK) begin
        case (state)
            state_t_IDLE: begin
                if (DIN_VALID) begin
                    cnt <= 0;
                    state <= state_t_RUN;
                end
            end
            state_t_RUN: begin
                cnt <= cnt + 1;
                intensity_out <= ((MASK_VALUE[cnt]) ? ( intensity_in ) : ( 8'h00 ));
                if (cnt == DEPTH - 1) begin
                    state <= state_t_IDLE;
                end
            end
        endcase
    end

    always_ff @ (posedge CLK) begin
        intensity_in <= INTENSITY_IN;
    end
endmodule
