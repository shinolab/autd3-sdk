module emission_raw #(
    parameter int unsigned DEPTH = 249
) (
    input var logic CLK,
    input var logic START,
    input var logic [16-1:0] IDX,
    emission_bus_if.out_raw_port EMISSION_BUS,
    output var logic [8-1:0] INTENSITY,
    output var logic [8-1:0] PHASE,
    output var logic DOUT_VALID
);
    typedef enum logic [2-1:0] {
        state_t_WAITING,
        state_t_BRAM_WAIT_0,
        state_t_BRAM_WAIT_1,
        state_t_RUN
    } state_t;

    logic [8-1:0] intensity;
    logic [8-1:0] phase;
    logic dout_valid;
    logic [64-1:0] data_out;
    logic [16-1:0] word;
    logic [8-1:0] addr;
    logic [$clog2(DEPTH)-1:0] cnt;
    (* fsm_encoding = "none" *)

    state_t state;

    initial begin
        state = state_t_WAITING;
    end

    always_comb EMISSION_BUS.RAW_IDX = IDX[9:0];
    always_comb EMISSION_BUS.RAW_ADDR = addr;
    always_comb EMISSION_BUS.RAW_RD_EN = state != state_t_WAITING;
    always_comb data_out = EMISSION_BUS.VALUE;
    always_comb word = data_out[cnt[1:0]*(16)+:(16)];

    always_comb INTENSITY = intensity;
    always_comb PHASE = phase;
    always_comb DOUT_VALID = dout_valid;

    always @ (posedge CLK) begin
        case (state)
            state_t_WAITING: begin
                dout_valid <= 1'b0;
                if (START) begin
                    addr <= 0;
                    state <= state_t_BRAM_WAIT_0;
                end
            end
            state_t_BRAM_WAIT_0: begin
                addr <= addr + 1;
                state <= state_t_BRAM_WAIT_1;
            end
            state_t_BRAM_WAIT_1: begin
                cnt <= 0;
                addr <= addr + 1;
                state <= state_t_RUN;
            end
            state_t_RUN: begin
                addr <= addr + 1;
                dout_valid <= 1;
                cnt <= cnt + 1;
                intensity <= word[15:8];
                phase <= word[7:0];
                if (cnt == DEPTH - 1) begin
                    state <= state_t_WAITING;
                end
            end
            default: begin
                state <= state_t_WAITING;
            end
        endcase
    end
endmodule
