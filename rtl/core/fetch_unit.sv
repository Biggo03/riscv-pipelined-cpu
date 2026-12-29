`timescale 1ns / 1ps
//==============================================================//
//  Module:       fetch_unit
//  File:         fetch_unit.sv
//  Description:  Controls instruction cache refill permission
//                during branch resolution and recovery.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        A redirect rearms the branch delay.
//==============================================================//
`include "control_macros.sv"

module fetch_unit (
    // Clock & reset_i
    input  logic        clk_i,
    input  logic        reset_i,

    // Control inputs
    input  logic        branch_cache_miss_i,
    input  logic [1:0]  branch_op_ex_i,
    input  logic        instr_lookup_hit_i,

    // Control outputs
    output logic        instr_refill_permit_o
);

    // ----- Delay FSM states -----
    typedef enum logic [0:0] {
        READY_TO_DELAY = 1'b0,
        DELAY_COMPLETE = 1'b1
    } delay_state_t;

    // ----- State registers -----
    delay_state_t dly_present_st;
    delay_state_t dly_nxt_st;

    // State update logic
    always_ff @(posedge clk_i) begin
        if (reset_i) dly_present_st <= READY_TO_DELAY;
        else         dly_present_st <= dly_nxt_st;
    end

    // Next state logic
    always_comb begin
        dly_nxt_st = dly_present_st;

        case (dly_present_st)
            READY_TO_DELAY: if (~instr_refill_permit_o & ~instr_lookup_hit_i)  dly_nxt_st = DELAY_COMPLETE;
            DELAY_COMPLETE: if (instr_lookup_hit_i | branch_cache_miss_i) dly_nxt_st = READY_TO_DELAY;
            default: dly_nxt_st = READY_TO_DELAY;
        endcase
    end

    // Recovery blocks replacement even after the branch delay has completed.
    assign instr_refill_permit_o = reset_i ? 1'b0 : ((branch_op_ex_i == `NON_BRANCH) |
                                              (dly_present_st == DELAY_COMPLETE)) &
                                              ~branch_cache_miss_i;

endmodule
