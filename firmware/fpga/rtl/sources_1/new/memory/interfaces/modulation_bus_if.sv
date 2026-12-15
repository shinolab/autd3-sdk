interface modulation_bus_if;
    logic [16-1:0] IDX;
    logic [8-1:0] VALUE;
    logic BANK;
    logic RD_EN;

    modport in_port (
        input IDX,
        output VALUE,
        input BANK,
        input RD_EN
    );

    modport out_port (
        output IDX,
        input VALUE,
        output BANK,
        output RD_EN
    );
endinterface
