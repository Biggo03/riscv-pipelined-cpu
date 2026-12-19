module fpga_reset_ctlr #(
    parameter int SYS_RST_CYCLES   = 2,
    parameter int LOCK_QUAL_CYCLES = 2,
    parameter int MMCM_RST_CYCLES  = 4
) (
    input logic ref_clk_i,
    input logic sys_clk_i,
    input logic sys_clk_lock_i,

    input logic reset_btn_i,

    output logic clk_reset_o,
    output logic sys_reset_o
);

    localparam int sys_rst_cntr_w   = $clog2(SYS_RST_CYCLES);
    localparam int lock_qual_cntr_w = $clog2(LOCK_QUAL_CYCLES);
    localparam int mmcm_rst_cntr_w  = $clog2(MMCM_RST_CYCLES);

    localparam int reset_sync_stages = 2;
    localparam int bit_sync_stages   = 2;

    localparam int wait_clear_cnt = reset_sync_stages + 2;
    localparam int wait_clear_cntr_w = $clog2(wait_clear_cnt);

    // System Reset Signals
    logic sys_reset_r = 1'b1;

    logic reset_req;
    logic reset_req_s2r;

    logic sys_clk_ready;
    logic sys_clk_ready_s2r;

    logic lock_lost_r   = 1'b1;
    logic lock_lost_s2r = 1'b1;

    logic [sys_rst_cntr_w-1:0] reset_req_cntr_r;
    logic [sys_rst_cntr_w-1:0] reset_req_cntr_nxt;

    logic [lock_qual_cntr_w-1:0] lock_qual_cntr_r;
    logic [lock_qual_cntr_w-1:0] lock_qual_cntr_nxt;

    logic [mmcm_rst_cntr_w-1:0] mmcm_reset_pulse_cntr_r;
    logic [mmcm_rst_cntr_w-1:0] mmcm_reset_pulse_cntr_nxt;

    logic [wait_clear_cntr_w-1:0] wait_clear_cntr_r;
    logic [wait_clear_cntr_w-1:0] wait_clear_cntr_nxt;

    typedef enum logic {
        RESET  = 1'b0,
        STEADY = 1'b1
    } sys_fsm_st_t;

    sys_fsm_st_t sys_fsm_present_st = RESET;
    sys_fsm_st_t sys_fsm_nxt_st;

    assign reset_req = reset_btn_i || !sys_clk_ready || lock_lost_r;

    reset_sync  #(
        .SYNC_STAGES(reset_sync_stages)
    ) u_reset_req_sync (
        .clk_i         (sys_clk_i),
        .async_reset_i (reset_req),

        .sync_reset_o  (reset_req_s2r)
    );

    reset_sync  #(
        .SYNC_STAGES(reset_sync_stages)
    ) u_sys_clk_ready_sync (
        .clk_i         (sys_clk_i),
        .async_reset_i (sys_clk_ready),

        .sync_reset_o  (sys_clk_ready_s2r)
    );

    always_ff @(posedge ref_clk_i, posedge reset_req_s2r) begin : sys_reset_fsm_seq
        if (reset_req_s2r) begin
            sys_fsm_present_st <= RESET;
            sys_reset_r        <= 1'b1;
            reset_req_cntr_r   <= 1'b0;
        end else begin
            sys_fsm_present_st <= sys_fsm_nxt_st;
            sys_reset_r        <= sys_reset_nxt;
            reset_req_cntr_r   <= reset_req_cntr_nxt;
        end
    end

    always_comb begin : sys_reset_comb
        sys_fsm_nxt_st = sys_fsm_present_st;

        case (sys_fsm_present_st)
            RESET: begin
                sys_reset_nxt = 1'b1;

                if (sys_clk_ready_s2r) begin
                    if (reset_req_cntr_r == '1) begin
                        reset_req_cntr_nxt = '0;
                        sys_fsm_nxt_st     = STEADY;
                    end else begin
                        reset_req_cntr_nxt = reset_req_cntr_r + 1;
                    end
                end else begin
                    reset_req_cntr_nxt = '0;
                end
            end

            STEADY: begin
                sys_reset_nxt = 1'b0;

            end

            default: sys_fsm_nxt_st = RESET;
        endcase

    end

    logic clk_reset_r = 1'b0;
    logic clk_reset_nxt;

    logic sys_clk_lock_s2r;

    typedef enum logic [1:0] {
        MONITOR      = 3'b000,
        WAIT_LOCK    = 3'b001,
        WAIT_CLEAR   = 3'b010,
        QUALIFY_LOCK = 3'b011,
        CLK_RESET    = 3'b100
    } clk_fsm_st_t;

    clk_fsm_st_t clk_fsm_present_st = WAIT_LOCK;
    clk_fsm_st_t clk_fsm_nxt_st;

    bit_sync #(
        .SYNC_STAGES(bit_sync_stages),
        .INIT_VAL(1'b0)
    ) u_lock_lost_sync (
        .clk_i       (ref_clk_i),
        .async_bit_i (lock_lost_r),
        .sync_bit_o  (lock_lost_s2r)
    );

    bit_sync #(
        .SYNC_STAGES(bit_sync_stages),
        .INIT_VAL(1'b0)
    ) u_sys_clk_lock_sync (
        .clk_i       (ref_clk_i),
        .async_bit_i (sys_clk_lock_i),
        .sync_bit_o  (sys_clk_lock_s2r)
    );

    reset_sync  #(
        .SYNC_STAGES(reset_sync_stages)
    ) u_lock_loss_stretch_sync (
        .clk_i         (sys_clk_i),
        .async_reset_i (!sys_clk_lock_i),

        .sync_reset_o  (lock_loss_stretch)
    );

    always_ff @(posedge ref_clk_i, negedge lock_loss_stretch) begin
        if (lock_loss_stretch) begin
            lock_lost_r <= 1'b1;
        end else if (clear_lock_lost) begin
            lock_lost_r <= 1'b0;
        end
    end

    always_ff @(posedge ref_clk_i) begin : sys_reset_fsm_seq
        if (clk_reset_r) begin

        end else begin
            clk_fsm_present_st <= clk_fsm_nxt_st;
            clk_reset_r        <= clk_reset_nxt;
        end
    end : sys_reset_seq

    always_comb begin : sys_reset_comb
        clk_fsm_nxt_st = MONITOR;

        clk_reset_nxt = 1'b0;
        clear_lock_lost = 1'b0;

        case (clk_fsm_present_st)
            MONITOR: begin
                sys_clk_ready = 1'b1;

                if (lock_lost_s2r) begin
                    clk_fsm_nxt_st = CLK_RESET;
                end
            end

            WAIT_LOCK: begin
                sys_clk_ready = 1'b0;

                if (lock_lost_s2r && sys_clk_lock_s2r) begin
                    clear_lock_lost     = 1'b1;
                    wait_clear_cntr_nxt = 0;
                    clk_fsm_nxt_st  = WAIT_CLEAR;
                end else begin
                    clear_lock_lost = 1'b0;
                end
            end

            WAIT_CLEAR: begin
                sys_clk_ready = 1'b0;

                if (wait_clear_cntr_r == wait_clear_cnt-1) begin
                    wait_clear_cntr_nxt = 0;

                    if (lock_lost_s2r) clk_fsm_nxt_st = CLK_RESET;
                    else               clk_fsm_nxt_st = QUALIFY_LOCK;
                end else begin
                    wait_clear_cntr_nxt = wait_clear_cntr_r + 1;
                end
            end

            QUALIFY_LOCK: begin
                sys_clk_ready   = 1'b0;

                if (lock_lost_s2r) begin
                    clk_fsm_nxt_st     = CLK_RESET;
                    lock_qual_cntr_nxt = 0;
                end else begin
                    if (lock_qual_cntr_r == LOCK_QUAL_CYCLES-1) begin
                        clk_fsm_nxt_st     = MONITOR;
                        lock_qual_cntr_nxt = 0;
                    end else begin
                        lock_qual_cntr_nxt = lock_qual_cntr_r + 1;
                    end
                end
            end

            CLK_RESET: begin
                sys_clk_ready = 1'b0;
                clk_reset_nxt = 1'b1;

                if (mmcm_reset_pulse_cntr_r == MMCM_RST_CYCLES-1) begin
                    clk_fsm_nxt_st = WAIT_LOCK;
                    mmcm_reset_pulse_cntr_nxt = 0;
                end else begin
                    mmcm_reset_pulse_cntr_nxt = mmcm_reset_pulse_cntr_r + 1;
                end

            end

            default: begin
                sys_clk_ready = 1'b0;
                clk_fsm_nxt_st = MONITOR;
            end
        endcase

    end : sys_reset_comb

endmodule
