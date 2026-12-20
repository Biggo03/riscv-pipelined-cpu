`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_clock_reset_ctlr
//  File:         fpga_clock_reset_ctlr.sv
//  Description:  Monitors MMCM lock and sequences clock reset
//                and lock qualification in the reference domain.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   LOCK_QUAL_CYCLES - lock qualification duration
//                MMCM_RST_CYCLES  - MMCM reset pulse duration
//
//  Notes:        Both durations are measured in ref_clk_i cycles.
//                The FSM starts in WAIT_LOCK with lock loss latched.
//==============================================================//

module fpga_clock_reset_ctlr #(
    parameter int LOCK_QUAL_CYCLES = 2,
    parameter int MMCM_RST_CYCLES  = 4
) (
    input logic ref_clk_i,
    input logic sys_clk_lock_i,

    output logic clk_reset_o,
    output logic sys_clk_ready_o,
    output logic lock_lost_o
);

    localparam int reset_sync_stages = 2;
    localparam int bit_sync_stages   = 2;

    localparam int wait_clear_cycles = bit_sync_stages + 2;
    localparam int max_mmcm_cycles   = (LOCK_QUAL_CYCLES > MMCM_RST_CYCLES)
                                       ? LOCK_QUAL_CYCLES : MMCM_RST_CYCLES;

    localparam int clk_fsm_cntr_w = $clog2((max_mmcm_cycles > wait_clear_cycles)
                                         ? max_mmcm_cycles : wait_clear_cycles);
    logic lock_lost_r = 1'b1;
    logic lock_lost_s2r;
    logic lock_loss_stretch;
    logic clear_lock_lost;

    logic [clk_fsm_cntr_w-1:0] clk_fsm_cntr_r = 0;
    logic [clk_fsm_cntr_w-1:0] clk_fsm_cntr_nxt;

    logic sys_clk_ready_r = 1'b0;
    logic sys_clk_ready_nxt;

    logic clk_reset_r = 1'b0;
    logic clk_reset_nxt;

    logic sys_clk_lock_s2r;

    typedef enum logic [2:0] {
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
        .INIT_VAL(1'b1)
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
        .clk_i         (ref_clk_i),
        .async_reset_i (!sys_clk_lock_i),

        .sync_reset_o  (lock_loss_stretch)
    );

    always_ff @(posedge ref_clk_i, posedge lock_loss_stretch) begin : lock_loss_stretch_reg
        if (lock_loss_stretch) begin
            lock_lost_r <= 1'b1;
        end else if (clear_lock_lost) begin
            lock_lost_r <= 1'b0;
        end
    end

    always_ff @(posedge ref_clk_i) begin : clk_reset_fsm_seq
        clk_fsm_present_st <= clk_fsm_nxt_st;
        clk_reset_r        <= clk_reset_nxt;
        clk_fsm_cntr_r     <= clk_fsm_cntr_nxt;
        sys_clk_ready_r    <= sys_clk_ready_nxt;
    end

    always_comb begin : clk_reset_fsm_comb
        clk_fsm_nxt_st = clk_fsm_present_st;
        clk_fsm_cntr_nxt = '0;

        clear_lock_lost = 1'b0;

        case (clk_fsm_present_st)
            MONITOR: begin
                if (lock_lost_s2r) begin
                    clk_fsm_nxt_st = CLK_RESET;
                end
            end

            WAIT_LOCK: begin
                if (lock_lost_s2r && sys_clk_lock_s2r) begin
                    clear_lock_lost     = 1'b1;
                    clk_fsm_nxt_st  = WAIT_CLEAR;
                end else begin
                    clear_lock_lost = 1'b0;
                end
            end

            WAIT_CLEAR: begin
                if (clk_fsm_cntr_r == wait_clear_cycles-1) begin
                    if (lock_lost_s2r) clk_fsm_nxt_st = CLK_RESET;
                    else               clk_fsm_nxt_st = QUALIFY_LOCK;
                end else begin
                    clk_fsm_cntr_nxt = clk_fsm_cntr_r + 1;
                end
            end

            QUALIFY_LOCK: begin
                if (lock_lost_s2r) begin
                    clk_fsm_nxt_st     = CLK_RESET;
                end else begin
                    if (clk_fsm_cntr_r == LOCK_QUAL_CYCLES-1) begin
                        clk_fsm_nxt_st     = MONITOR;
                    end else begin
                        clk_fsm_cntr_nxt = clk_fsm_cntr_r + 1;
                    end
                end
            end

            CLK_RESET: begin
                if (clk_fsm_cntr_r == MMCM_RST_CYCLES-1) begin
                    clk_fsm_nxt_st = WAIT_LOCK;
                end else begin
                    clk_fsm_cntr_nxt = clk_fsm_cntr_r + 1;
                end

            end

            default: begin
                clk_fsm_nxt_st = CLK_RESET;
            end
        endcase

        // Registered Moore outputs, aligned with state transitions
        sys_clk_ready_nxt = (clk_fsm_nxt_st == MONITOR);
        clk_reset_nxt     = (clk_fsm_nxt_st == CLK_RESET);
    end


    assign sys_clk_ready_o = sys_clk_ready_r;
    assign clk_reset_o     = clk_reset_r;
    assign lock_lost_o     = lock_lost_r;

endmodule
