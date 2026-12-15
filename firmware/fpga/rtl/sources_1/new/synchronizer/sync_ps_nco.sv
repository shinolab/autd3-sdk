module sync_ps_nco (
    input var logic PSCLK,
    input var logic signed [16-1:0] RATE,
    input var logic RATE_TOGGLE,
    input var logic PSDONE,
    output var logic PSEN,
    output var logic PSINCDEC
);
    localparam int AccWidth = 18;
    localparam logic [6-1:0] BusyTimeout = 6'd63;

    logic rate_updated;

    cdc_toggle rate_cdc (
        .CLK (PSCLK),
        .TOGGLE (RATE_TOGGLE),
        .PULSE (rate_updated)
    );

    logic signed [16-1:0] rate;

    logic [16-1:0] mag;

    logic [AccWidth-1:0] acc;

    logic carry;

    logic [3-1:0] pending;

    logic busy;

    logic [6-1:0] busy_cnt;

    logic psen;

    logic psincdec;

    initial begin
        rate = '0;
        mag = '0;
        acc = '0;
        carry = 1'b0;
        pending = '0;
        busy = 1'b0;
        busy_cnt = '0;
        psen = 1'b0;
        psincdec = 1'b0;
    end

    always_comb PSEN = psen;
    always_comb PSINCDEC = psincdec;

    logic [(AccWidth + 1)-1:0] acc_sum;
    logic issue;
    always_comb acc_sum = {1'b0, acc} + mag;
    always_comb issue = ~busy & ~psen & (pending != 3'd0);

    always @ (posedge PSCLK) begin
        psen <= 1'b0;

        if (rate_updated) begin
            rate <= RATE;
        end
        mag <= ((rate[15]) ? ( 16'(-rate) ) : ( 16'(rate) ));
        acc <= acc_sum[AccWidth - 1:0];
        carry <= acc_sum[AccWidth];

        if (rate_updated & (RATE[15] != rate[15])) begin
            pending <= '0;
        end else begin
            pending <= pending + (((carry & (pending != 3'd7)) ? ( 3'd1 ) : ( 3'd0 )))
                - (((issue) ? ( 3'd1 ) : ( 3'd0 )));
        end

        if (issue) begin
            psen <= 1'b1;
            psincdec <= rate[15];
            busy <= 1'b1;
            busy_cnt <= '0;
        end else if (PSDONE | (busy_cnt == BusyTimeout)) begin
            busy <= 1'b0;
        end else if (busy) begin
            busy_cnt <= busy_cnt + 1'b1;
        end
    end
endmodule
