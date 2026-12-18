package params;
    localparam int NumTransducers = 249;
    localparam int NumBanks = 2;

    localparam int EmissionMaxIndices = 1024;
    localparam int EmissionSlotWords = 256;
    localparam int FocusWords = 4;
    localparam int EmissionWrAddrWidth = $clog2(EmissionMaxIndices * EmissionSlotWords);
    localparam int EmissionRdAddrWidth = $clog2(EmissionMaxIndices * 64);
    localparam int NumFociMax = 8;

    localparam bit [16-1:0] RepInfinite = 16'hFFFF;
    localparam int SyncCycleTicks = 20480;

    localparam int FuncDynamicFreqBit = 1;
    localparam int FuncFlashOtaBit = 2;
    localparam int FuncStrictSilencerGuardBit = 3;
    localparam int FuncCpuWatchdogBit = 4;
    localparam int FuncSyncPhaseLockBit = 5;
    localparam int FuncEmulatorBit = 7;

    localparam int SetResultTransitionInvalidBit = 15;

    localparam bit [24-1:0] FlashWritableBase = 24'h800000;
    localparam bit [25-1:0] FlashEnd = 25'h1000000;
    localparam bit [24-1:0] FlashImageBase = 24'h800100;
    localparam int FlashBufBytes = 1024;
    localparam bit [32-1:0] FlashUsrAccessGolden = 32'h474F4C44;
    localparam bit [32-1:0] FlashUsrAccessUpdate = 32'h55504454;

    localparam bit [8-1:0] VersionNumMajor = 8'd0;
    localparam bit [8-1:0] VersionNumMinor = 8'd16;
    localparam bit [8-1:0] VersionNumPatch = 8'd0;

    typedef enum int {
        CTL_FLAG_BIT_MOD_SET = $bits(int)'(0),
        CTL_FLAG_BIT_PATTERN_SET = $bits(int)'(1),
        CTL_FLAG_BIT_SILENCER_SET = $bits(int)'(2),
        CTL_FLAG_BIT_DEBUG_SET = $bits(int)'(4),
        CTL_FLAG_BIT_SYNC_SET = $bits(int)'(5),
        CTL_FLAG_BIT_GPIO_IN_0 = $bits(int)'(8),
        CTL_FLAG_BIT_GPIO_IN_1 = $bits(int)'(9),
        CTL_FLAG_BIT_GPIO_IN_2 = $bits(int)'(10),
        CTL_FLAG_BIT_GPIO_IN_3 = $bits(int)'(11),
        CTL_FLAG_BIT_FAILSAFE = $bits(int)'(12),
        CTL_FLAG_BIT_FORCE_FAN = $bits(int)'(13)
    } CTL_FLAG_BIT;

    typedef enum int {
        FPGA_STATE_BIT_THERMAL_ASSERT = $bits(int)'(0),
        FPGA_STATE_BIT_MOD_BANK = $bits(int)'(1),
        FPGA_STATE_BIT_PATTERN_BANK = $bits(int)'(2),
        FPGA_STATE_BIT_PATTERN_MODE = $bits(int)'(3),
        FPGA_STATE_BIT_PATTERN_STOPPED = $bits(int)'(4),
        FPGA_STATE_BIT_MOD_STOPPED = $bits(int)'(5),
        FPGA_STATE_BIT_PATTERN_TRANSITION_PENDING = $bits(int)'(6),
        FPGA_STATE_BIT_MOD_TRANSITION_PENDING = $bits(int)'(7)
    } FPGA_STATE_BIT;

    typedef enum logic [8-1:0] {
        BRAM_SELECT_CONTROLLER = $bits(logic [8-1:0])'(8'h00),
        BRAM_SELECT_PHASE_CORR = $bits(logic [8-1:0])'(8'h01),
        BRAM_SELECT_OUTPUT_MASK = $bits(logic [8-1:0])'(8'h02),
        BRAM_SELECT_FLASH = $bits(logic [8-1:0])'(8'h03),
        BRAM_SELECT_FLASH_BUF = $bits(logic [8-1:0])'(8'h04),
        BRAM_SELECT_PWE_TABLE = $bits(logic [8-1:0])'(8'h06),
        BRAM_SELECT_WATCHDOG = $bits(logic [8-1:0])'(8'h07),
        BRAM_SELECT_SYNC_PS = $bits(logic [8-1:0])'(8'h08),
        BRAM_SELECT_CLK = $bits(logic [8-1:0])'(8'h09),
        BRAM_SELECT_MOD = $bits(logic [8-1:0])'(8'h40),
        BRAM_SELECT_EMISSION = $bits(logic [8-1:0])'(8'hC0)
    } BRAM_SELECT;

    typedef enum logic [8-1:0] {
        ADDR_FLASH_CMD = $bits(logic [8-1:0])'(8'h00),
        ADDR_FLASH_ADDR_0 = $bits(logic [8-1:0])'(8'h01),
        ADDR_FLASH_ADDR_1 = $bits(logic [8-1:0])'(8'h02),
        ADDR_FLASH_LEN_0 = $bits(logic [8-1:0])'(8'h03),
        ADDR_FLASH_LEN_1 = $bits(logic [8-1:0])'(8'h04),
        ADDR_FLASH_STATUS = $bits(logic [8-1:0])'(8'h05),
        ADDR_FLASH_RESULT_0 = $bits(logic [8-1:0])'(8'h06),
        ADDR_FLASH_RESULT_1 = $bits(logic [8-1:0])'(8'h07),
        ADDR_FLASH_USR_ACCESS_0 = $bits(logic [8-1:0])'(8'h08),
        ADDR_FLASH_USR_ACCESS_1 = $bits(logic [8-1:0])'(8'h09)
    } ADDR_FLASH;

    typedef enum logic [8-1:0] {
        ADDR_WATCHDOG_KICK = $bits(logic [8-1:0])'(8'h00),
        ADDR_WATCHDOG_TIMEOUT = $bits(logic [8-1:0])'(8'h01),
        ADDR_WATCHDOG_RELEASE = $bits(logic [8-1:0])'(8'h02),
        ADDR_WATCHDOG_STATE = $bits(logic [8-1:0])'(8'h03)
    } ADDR_WATCHDOG;

    typedef enum logic [8-1:0] {
        ADDR_SYNC_PS_CTL = $bits(logic [8-1:0])'(8'h00),
        ADDR_SYNC_PS_KP = $bits(logic [8-1:0])'(8'h01),
        ADDR_SYNC_PS_KI = $bits(logic [8-1:0])'(8'h02),
        ADDR_SYNC_PS_KF = $bits(logic [8-1:0])'(8'h03),
        ADDR_SYNC_PS_STATS_CTL = $bits(logic [8-1:0])'(8'h04),
        ADDR_SYNC_PS_DIFF_MIN = $bits(logic [8-1:0])'(8'h05),
        ADDR_SYNC_PS_DIFF_MAX = $bits(logic [8-1:0])'(8'h06),
        ADDR_SYNC_PS_DIFF_OUTLIERS = $bits(logic [8-1:0])'(8'h07),
        ADDR_SYNC_PS_RATE_MIN = $bits(logic [8-1:0])'(8'h08),
        ADDR_SYNC_PS_RATE_MAX = $bits(logic [8-1:0])'(8'h09),
        ADDR_SYNC_PS_FINE_EXITS = $bits(logic [8-1:0])'(8'h0A),
        ADDR_SYNC_PS_TDC_BUF = $bits(logic [8-1:0])'(8'h80)
    } ADDR_SYNC_PS;

    typedef enum logic [8-1:0] {
        ADDR_CLK_CTL = $bits(logic [8-1:0])'(8'h00),
        ADDR_CLK_STATUS = $bits(logic [8-1:0])'(8'h01),
        ADDR_CLK_DRP_LEN = $bits(logic [8-1:0])'(8'h02),
        ADDR_CLK_CYCLE_TICKS = $bits(logic [8-1:0])'(8'h05),
        ADDR_CLK_DRP_ADDR = $bits(logic [8-1:0])'(8'h10),
        ADDR_CLK_DRP_KEEP = $bits(logic [8-1:0])'(8'h20),
        ADDR_CLK_DRP_DATA = $bits(logic [8-1:0])'(8'h30)
    } ADDR_CLK;

    typedef enum logic [8-1:0] {
        FLASH_OP_CRC32 = $bits(logic [8-1:0])'(8'h02),
        FLASH_OP_ERASE = $bits(logic [8-1:0])'(8'h03),
        FLASH_OP_PROGRAM = $bits(logic [8-1:0])'(8'h04),
        FLASH_OP_REBOOT = $bits(logic [8-1:0])'(8'h05)
    } FLASH_OP;

    typedef enum logic [8-1:0] {
        FLASH_ERR_NONE = $bits(logic [8-1:0])'(8'h00),
        FLASH_ERR_PROTECTED = $bits(logic [8-1:0])'(8'h01),
        FLASH_ERR_TIMEOUT = $bits(logic [8-1:0])'(8'h02),
        FLASH_ERR_INVALID = $bits(logic [8-1:0])'(8'h03)
    } FLASH_ERR;

    typedef enum logic [8-1:0] {
        TRANSITION_MODE_SYNC_IDX = $bits(logic [8-1:0])'(8'h00),
        TRANSITION_MODE_SYS_TIME = $bits(logic [8-1:0])'(8'h01),
        TRANSITION_MODE_GPIO = $bits(logic [8-1:0])'(8'h02),
        TRANSITION_MODE_EXT = $bits(logic [8-1:0])'(8'hF0),
        TRANSITION_MODE_IMMEDIATE = $bits(logic [8-1:0])'(8'hFF)
    } TRANSITION_MODE;

    typedef enum logic {
        EMISSION_TYPE_FOCI = $bits(logic)'(1'b0),
        EMISSION_TYPE_RAW = $bits(logic)'(1'b1)
    } EMISSION_TYPE;

    typedef enum int {
        SILENCER_FLAG_BIT_FIXED_UPDATE_RATE_MODE = $bits(int)'(0),
        SILENCER_FLAG_BIT_STRICT_MODE = $bits(int)'(1)
    } SILENCER_FLAG_BIT;

    typedef enum logic [8-1:0] {
        GPIO_O_TYPE_NONE = $bits(logic [8-1:0])'(8'h00),
        GPIO_O_TYPE_BASE_SIG = $bits(logic [8-1:0])'(8'h01),
        GPIO_O_TYPE_THERMO = $bits(logic [8-1:0])'(8'h02),
        GPIO_O_TYPE_FORCE_FAN = $bits(logic [8-1:0])'(8'h03),
        GPIO_O_TYPE_SYNC = $bits(logic [8-1:0])'(8'h10),
        GPIO_O_TYPE_SYNC_RAW = $bits(logic [8-1:0])'(8'h11),
        GPIO_O_TYPE_MOD_BANK = $bits(logic [8-1:0])'(8'h20),
        GPIO_O_TYPE_MOD_IDX = $bits(logic [8-1:0])'(8'h21),
        GPIO_O_TYPE_PATTERN_BANK = $bits(logic [8-1:0])'(8'h50),
        GPIO_O_TYPE_PATTERN_IDX = $bits(logic [8-1:0])'(8'h51),
        GPIO_O_TYPE_IS_STM_MODE = $bits(logic [8-1:0])'(8'h52),
        GPIO_O_TYPE_SYS_TIME_EQ = $bits(logic [8-1:0])'(8'h60),
        GPIO_O_TYPE_SYNC_DIFF = $bits(logic [8-1:0])'(8'h70),
        GPIO_O_TYPE_PWM_OUT = $bits(logic [8-1:0])'(8'hE0),
        GPIO_O_TYPE_DIRECT = $bits(logic [8-1:0])'(8'hF0)
    } GPIO_O_TYPE;

    typedef enum logic [8-1:0] {
        ADDR_CTL_FLAG = $bits(logic [8-1:0])'(8'h00),
        ADDR_FPGA_STATE = $bits(logic [8-1:0])'(8'h01),
        ADDR_VERSION_NUM_MAJOR = $bits(logic [8-1:0])'(8'h02),
        ADDR_VERSION_NUM_MINOR = $bits(logic [8-1:0])'(8'h03),
        ADDR_VERSION_NUM_PATCH = $bits(logic [8-1:0])'(8'h04),
        ADDR_FUNCTION_BITS = $bits(logic [8-1:0])'(8'h05),
        ADDR_SILENCER_SET_RESULT = $bits(logic [8-1:0])'(8'h06),
        ADDR_SYNC_TIME_0 = $bits(logic [8-1:0])'(8'h10),
        ADDR_SYNC_TIME_1 = $bits(logic [8-1:0])'(8'h11),
        ADDR_SYNC_TIME_2 = $bits(logic [8-1:0])'(8'h12),
        ADDR_SYNC_TIME_3 = $bits(logic [8-1:0])'(8'h13),
        ADDR_MOD_MEM_WR_BANK = $bits(logic [8-1:0])'(8'h20),
        ADDR_MOD_MEM_WR_PAGE = $bits(logic [8-1:0])'(8'h21),
        ADDR_MOD_REQ_RD_BANK = $bits(logic [8-1:0])'(8'h22),
        ADDR_MOD_CYCLE0 = $bits(logic [8-1:0])'(8'h23),
        ADDR_MOD_CYCLE1 = $bits(logic [8-1:0])'(8'h24),
        ADDR_MOD_FREQ_DIV0 = $bits(logic [8-1:0])'(8'h25),
        ADDR_MOD_FREQ_DIV1 = $bits(logic [8-1:0])'(8'h26),
        ADDR_MOD_REP0 = $bits(logic [8-1:0])'(8'h27),
        ADDR_MOD_REP1 = $bits(logic [8-1:0])'(8'h28),
        ADDR_MOD_TRANSITION_MODE = $bits(logic [8-1:0])'(8'h29),
        ADDR_MOD_TRANSITION_VALUE_0 = $bits(logic [8-1:0])'(8'h2A),
        ADDR_MOD_TRANSITION_VALUE_1 = $bits(logic [8-1:0])'(8'h2B),
        ADDR_MOD_TRANSITION_VALUE_2 = $bits(logic [8-1:0])'(8'h2C),
        ADDR_MOD_TRANSITION_VALUE_3 = $bits(logic [8-1:0])'(8'h2D),
        ADDR_SILENCER_FLAG = $bits(logic [8-1:0])'(8'h40),
        ADDR_SILENCER_UPDATE_RATE_INTENSITY = $bits(logic [8-1:0])'(8'h41),
        ADDR_SILENCER_UPDATE_RATE_PHASE = $bits(logic [8-1:0])'(8'h42),
        ADDR_SILENCER_COMPLETION_STEPS_INTENSITY = $bits(logic [8-1:0])'(8'h43),
        ADDR_SILENCER_COMPLETION_STEPS_PHASE = $bits(logic [8-1:0])'(8'h44),
        ADDR_PATTERN_MEM_WR_BANK = $bits(logic [8-1:0])'(8'h50),
        ADDR_PATTERN_MEM_WR_PAGE = $bits(logic [8-1:0])'(8'h51),
        ADDR_PATTERN_REQ_RD_BANK = $bits(logic [8-1:0])'(8'h52),
        ADDR_PATTERN_CYCLE0 = $bits(logic [8-1:0])'(8'h53),
        ADDR_PATTERN_CYCLE1 = $bits(logic [8-1:0])'(8'h54),
        ADDR_PATTERN_FREQ_DIV0 = $bits(logic [8-1:0])'(8'h55),
        ADDR_PATTERN_FREQ_DIV1 = $bits(logic [8-1:0])'(8'h56),
        ADDR_PATTERN_REP0 = $bits(logic [8-1:0])'(8'h57),
        ADDR_PATTERN_REP1 = $bits(logic [8-1:0])'(8'h58),
        ADDR_PATTERN_MODE0 = $bits(logic [8-1:0])'(8'h59),
        ADDR_PATTERN_MODE1 = $bits(logic [8-1:0])'(8'h5A),
        ADDR_PATTERN_SOUND_SPEED0 = $bits(logic [8-1:0])'(8'h5B),
        ADDR_PATTERN_SOUND_SPEED1 = $bits(logic [8-1:0])'(8'h5C),
        ADDR_PATTERN_NUM_FOCI0 = $bits(logic [8-1:0])'(8'h5D),
        ADDR_PATTERN_NUM_FOCI1 = $bits(logic [8-1:0])'(8'h5E),
        ADDR_PATTERN_TRANSITION_MODE = $bits(logic [8-1:0])'(8'h5F),
        ADDR_PATTERN_TRANSITION_VALUE_0 = $bits(logic [8-1:0])'(8'h60),
        ADDR_PATTERN_TRANSITION_VALUE_1 = $bits(logic [8-1:0])'(8'h61),
        ADDR_PATTERN_TRANSITION_VALUE_2 = $bits(logic [8-1:0])'(8'h62),
        ADDR_PATTERN_TRANSITION_VALUE_3 = $bits(logic [8-1:0])'(8'h63),
        ADDR_DEBUG_VALUE0_0 = $bits(logic [8-1:0])'(8'hF0),
        ADDR_DEBUG_VALUE0_1 = $bits(logic [8-1:0])'(8'hF1),
        ADDR_DEBUG_VALUE0_2 = $bits(logic [8-1:0])'(8'hF2),
        ADDR_DEBUG_VALUE0_3 = $bits(logic [8-1:0])'(8'hF3),
        ADDR_DEBUG_VALUE1_0 = $bits(logic [8-1:0])'(8'hF4),
        ADDR_DEBUG_VALUE1_1 = $bits(logic [8-1:0])'(8'hF5),
        ADDR_DEBUG_VALUE1_2 = $bits(logic [8-1:0])'(8'hF6),
        ADDR_DEBUG_VALUE1_3 = $bits(logic [8-1:0])'(8'hF7),
        ADDR_DEBUG_VALUE2_0 = $bits(logic [8-1:0])'(8'hF8),
        ADDR_DEBUG_VALUE2_1 = $bits(logic [8-1:0])'(8'hF9),
        ADDR_DEBUG_VALUE2_2 = $bits(logic [8-1:0])'(8'hFA),
        ADDR_DEBUG_VALUE2_3 = $bits(logic [8-1:0])'(8'hFB),
        ADDR_DEBUG_VALUE3_0 = $bits(logic [8-1:0])'(8'hFC),
        ADDR_DEBUG_VALUE3_1 = $bits(logic [8-1:0])'(8'hFD),
        ADDR_DEBUG_VALUE3_2 = $bits(logic [8-1:0])'(8'hFE),
        ADDR_DEBUG_VALUE3_3 = $bits(logic [8-1:0])'(8'hFF)
    } ADDR;
endpackage
