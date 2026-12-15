module cdc_toggle (
    input var logic CLK,
    input var logic TOGGLE,
    output var logic PULSE
);
    logic toggle_sync;

    logic toggle_seen;

    initial begin
        toggle_seen = 1'b0;
    end

    cdc_sync cdc_sync_0 (
        .CLK (CLK),
        .D (TOGGLE),
        .Q (toggle_sync)
    );

    always_comb PULSE = toggle_seen != toggle_sync;

    always @ (posedge CLK) begin
        toggle_seen <= toggle_sync;
    end
endmodule
