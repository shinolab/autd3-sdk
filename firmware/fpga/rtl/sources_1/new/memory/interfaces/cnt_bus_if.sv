interface cnt_bus_if;
    logic WE;
    logic [8-1:0] ADDR;
    logic [16-1:0] DIN;
    logic [16-1:0] DOUT;

    modport in_port (
        input WE,
        input ADDR,
        input DIN,
        output DOUT
    );

    modport out_port (
        output WE,
        output ADDR,
        output DIN,
        input DOUT
    );
endinterface
