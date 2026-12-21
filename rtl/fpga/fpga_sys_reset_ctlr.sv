`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_sys_reset_ctlr
//  File:         fpga_sys_reset_ctlr.sv
//  Description:  Asserts active-high system reset on a button press,
//                clock unavailability, or loss of clock lock.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   SYS_RST_CYCLES - system clock cycles to hold reset after the synchronized request clears
//
//  Notes:        Internal reset sys_reset_r asserts asynchronously and
//                releases on a rising edge of sys_clk_i after the hold.
//                External reset sys_reset_o starts asserted. Its assertion
//                and release pass through a two-stage sys_clk_i synchronizer.
//==============================================================//

module fpga_sys_reset_ctlr #(
    parameter int SYS_RST_CYCLES = 8
) (
    input logic sys_clk_i,

    input logic reset_btn_i,
    input logic sys_clk_ready_i,
    input logic lock_lost_i,

    output logic sys_reset_o
);

    localparam int sys_rst_cntr_w = (SYS_RST_CYCLES > 1) ? $clog2(SYS_RST_CYCLES) : 1;

    localparam int reset_sync_stages = 2;
    localparam int bit_sync_stages   = 2;

    logic sys_reset_r = 1'b1;
    logic sys_reset_nxt;
    logic sys_reset_s2r;

    logic reset_req;
    logic reset_req_s2r;

    logic [sys_rst_cntr_w-1:0] reset_req_cntr_r = 0;
    logic [sys_rst_cntr_w-1:0] reset_req_cntr_nxt;

    typedef enum logic {
        RESET  = 1'b0,
        STEADY = 1'b1
    } sys_fsm_st_t;

    sys_fsm_st_t sys_fsm_present_st = RESET;
    sys_fsm_st_t sys_fsm_nxt_st;

    assign reset_req = reset_btn_i || !sys_clk_ready_i || lock_lost_i;

    reset_sync  #(
        .SYNC_STAGES(reset_sync_stages)
    ) u_reset_req_sync (
        .clk_i         (sys_clk_i),
        .async_reset_i (reset_req),

        .sync_reset_o  (reset_req_s2r)
    );

    always_ff @(posedge sys_clk_i, posedge reset_req_s2r) begin : sys_reset_fsm_seq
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
        reset_req_cntr_nxt = reset_req_cntr_r;

        case (sys_fsm_present_st)
            RESET: begin
                if (reset_req_cntr_r == SYS_RST_CYCLES-1) begin
                    reset_req_cntr_nxt = '0;
                    sys_fsm_nxt_st     = STEADY;
                end else begin
                    reset_req_cntr_nxt = reset_req_cntr_r + 1;
                end
            end

            STEADY: begin
                // async reset handles transition
                sys_fsm_nxt_st = STEADY;
            end

            default: begin
                sys_fsm_nxt_st = RESET;
            end
        endcase

        sys_reset_nxt = (sys_fsm_nxt_st == RESET);
    end

    bit_sync #(
        .SYNC_STAGES(bit_sync_stages),
        .INIT_VAL(1'b1)
    ) u_sys_reset_sync (
        .clk_i       (sys_clk_i),
        .async_bit_i (sys_reset_r),
        .sync_bit_o  (sys_reset_s2r)
    );

    assign sys_reset_o = sys_reset_s2r;

endmodule
