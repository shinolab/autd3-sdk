interface memory_bus_if;
    logic BUS_CLK;
    logic CS_N;
    logic WE_N;
    logic [16-1:0] BRAM_ADDR;
    logic [16-1:0] DATA_IN;
    logic [16-1:0] DATA_OUT;

    modport bram_port (
        input BUS_CLK,
        input CS_N,
        input WE_N,
        input BRAM_ADDR,
        input DATA_IN,
        output DATA_OUT
    );
endinterface
