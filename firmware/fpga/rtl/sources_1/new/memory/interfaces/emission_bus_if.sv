interface emission_bus_if;
    logic [16-1:0] ADDR;
    logic [64-1:0] VALUE;
    logic BANK;
    logic RD_EN;

    logic [10-1:0] RAW_IDX;
    logic [8-1:0] RAW_ADDR;
    logic [16-1:0] FOCUS_IDX;

    logic RAW_RD_EN;
    logic FOCUS_RD_EN;

    modport in_port (
        input ADDR,
        output VALUE,
        input BANK,
        input RD_EN
    );

    modport emission_port (
        output ADDR,
        output BANK,
        output RD_EN,
        input RAW_IDX,
        input RAW_ADDR,
        input FOCUS_IDX,
        input RAW_RD_EN,
        input FOCUS_RD_EN
    );

    modport out_raw_port (
        output RAW_IDX,
        output RAW_ADDR,
        input VALUE,
        output RAW_RD_EN
    );

    modport out_focus_port (
        output FOCUS_IDX,
        input VALUE,
        output FOCUS_RD_EN
    );
endinterface
