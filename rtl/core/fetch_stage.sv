`timescale 1ns / 1ps
//==============================================================//
//  Module:       fetch_stage
//  File:         fetch_stage.sv
//  Description:  All logic contained within the fetch pipeline stage, along with its pipeline register
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        N/A
//==============================================================//
`include "control_macros.sv"

module fetch_stage (
    // Clock & reset_i
    input  logic        clk_i,
    input  logic        reset_i,

    // Control inputs
    input  logic [1:0]  pc_src_i,
    input  logic        stall_if_i,
    input  logic [1:0]  branch_op_ex_i,
    input  logic        branch_cache_miss_i,
    input  logic        instr_lookup_hit_i,

    // Control outputs
    output logic        instr_refill_permit_o,

    // pc inputs
    input  logic [31:0] pc_target_ex_i,
    input  logic [31:0] pc_plus4_ex_i,
    input  logic [31:0] pred_pc_target_if_i,

    // pc outputs
    output logic [31:0] pc_if_o,
    output logic [31:0] pc_plus4_if_o
);

    // ---- Intermediate signal ----
    logic [31:0] pc_next_if;

    //pc Register logic
    always_comb begin
        case(pc_src_i)
            `PC_SRC_SEQ_F:    pc_next_if = pc_plus4_if_o;
            `PC_SRC_PRED_F:   pc_next_if = pred_pc_target_if_i;
            `PC_SRC_SEQ_E:    pc_next_if = pc_plus4_ex_i;
            `PC_SRC_TARGET_E: pc_next_if = pc_target_ex_i;
            default:          pc_next_if = '0;
        endcase
    end

    fetch_unit u_fetch_unit (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Control inputs
        .branch_cache_miss_i            (branch_cache_miss_i),
        .branch_op_ex_i                 (branch_op_ex_i),
        .instr_lookup_hit_i             (instr_lookup_hit_i),

        // Control outputs
        .instr_refill_permit_o          (instr_refill_permit_o)
    );

    flop u_pc_reg (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset                          (reset_i),
        .en                             (~stall_if_i),

        // data_i input
        .D                              (pc_next_if),

        // data_i output
        .Q                              (pc_if_o)
    );

    adder u_adder_pc_plus4 (
        // data_i inputs
        .a                              (pc_if_o),
        .b                              (4),

        // data_i output
        .y                              (pc_plus4_if_o)
    );

endmodule
