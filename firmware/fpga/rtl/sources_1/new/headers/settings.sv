package settings;
    typedef struct packed {
        logic UPDATE;
        logic REQ_RD_BANK;
        logic [8-1:0] TRANSITION_MODE;
        logic [64-1:0] TRANSITION_VALUE;
        logic [2-1:0][16-1:0] CYCLE;
        logic [2-1:0][16-1:0] FREQ_DIV;
        logic [2-1:0][16-1:0] REP;
    } mod_settings_t;

    typedef struct packed {
        logic UPDATE;
        logic REQ_RD_BANK;
        logic [8-1:0] TRANSITION_MODE;
        logic [64-1:0] TRANSITION_VALUE;
        logic [2-1:0] MODE;
        logic [2-1:0][16-1:0] CYCLE;
        logic [2-1:0][16-1:0] FREQ_DIV;
        logic [2-1:0][16-1:0] REP;
        logic [2-1:0][16-1:0] SOUND_SPEED;
        logic [2-1:0][8-1:0] NUM_FOCI;
    } pattern_settings_t;

    typedef struct packed {
        logic UPDATE;
        logic [8-1:0] FLAG;
        logic [16-1:0] UPDATE_RATE_INTENSITY;
        logic [16-1:0] UPDATE_RATE_PHASE;
        logic [16-1:0] COMPLETION_STEPS_INTENSITY;
        logic [16-1:0] COMPLETION_STEPS_PHASE;
    } silencer_settings_t;

    typedef struct packed {
        logic UPDATE;
        logic [64-1:0] SYNC_TIME;
    } sync_settings_t;

    typedef struct packed {
        logic UPDATE;
        logic [4-1:0][64-1:0] VALUE;
    } debug_settings_t;

    typedef struct packed {
        logic UPDATE;
        logic ENABLE;
        logic [16-1:0] KP;
        logic [16-1:0] KI;
        logic [16-1:0] KF;
    } sync_ps_settings_t;

    typedef struct packed {
        logic EDGE;
        logic FINE;
        logic signed [14-1:0] EDGE_DIFF;
        logic signed [16-1:0] RATE;
    } sync_ps_status_t;

    typedef struct packed {
        logic START;
        logic SOURCE;
    } sync_tdc_ctl_t;

    typedef struct packed {
        logic CAPTURING;
        logic LOCKED;
        logic WE;
        logic [7-1:0] ADDR;
        logic [16-1:0] DATA;
    } sync_tdc_status_t;

    typedef struct packed {
        logic [11-1:0] AWADDR;
        logic AWVALID;
        logic [32-1:0] WDATA;
        logic WVALID;
        logic BREADY;
    } clk_axi_req_t;

    typedef struct packed {
        logic AWREADY;
        logic WREADY;
        logic BVALID;
    } clk_axi_resp_t;
endpackage
