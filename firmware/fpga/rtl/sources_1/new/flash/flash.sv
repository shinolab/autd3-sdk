module flash #(
    parameter int unsigned POLL_INTERVAL = 20480,
    parameter int unsigned POLL_LIMIT = 5000
) (
    input var logic CLK,
    input var logic LOCKED,
    input var logic EOS,
    input var logic [32-1:0] USR_ACCESS,
    flash_bus_if.core_port FLASH_BUS,
    output var logic SCK,
    output var logic CS_N,
    output var logic MOSI,
    input var logic MISO,
    output var logic ICAP_CSIB,
    output var logic [32-1:0] ICAP_I
);
    logic eos_sync;
    logic reboot;
    logic start;

    cdc_sync eos_cdc (
        .CLK (CLK),
        .D (EOS),
        .Q (eos_sync)
    );

    always_ff @ (posedge CLK) begin
        start <= eos_sync & LOCKED;
    end

    always_comb FLASH_BUS.USR_ACCESS = USR_ACCESS;

    flash_spi #(
        .POLL_INTERVAL (POLL_INTERVAL),
        .POLL_LIMIT (POLL_LIMIT)
    ) flash_spi_0 (
        .CLK (CLK),
        .START (start),
        .CMD_VALID (FLASH_BUS.CMD_VALID),
        .CMD_ACCEPT (FLASH_BUS.CMD_ACCEPT),
        .CMD_OP (FLASH_BUS.CMD_OP),
        .CMD_ADDR (FLASH_BUS.CMD_ADDR),
        .CMD_LEN (FLASH_BUS.CMD_LEN),
        .BUF_IDX (FLASH_BUS.BUF_IDX),
        .BUF_BYTE (FLASH_BUS.BUF_BYTE),
        .DONE (FLASH_BUS.DONE),
        .ERR (FLASH_BUS.ERR),
        .RESULT (FLASH_BUS.RESULT),
        .REBOOT (reboot),
        .SCK (SCK),
        .CS_N (CS_N),
        .MOSI (MOSI),
        .MISO (MISO)
    );

    flash_iprog flash_iprog_0 (
        .CLK (CLK),
        .START (reboot & LOCKED),
        .ICAP_CSIB (ICAP_CSIB),
        .ICAP_I (ICAP_I)
    );
endmodule
