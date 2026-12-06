`timescale 1ns / 1ps
//==============================================================//
//  Module:       branch_predictor
//  File:         branch_predictor.sv
//  Description:  Combination of GHR and BranchingBuffer in order to determine branch predictions
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        N/A
//==============================================================//

module branch_predictor (
    // Clock & reset_i
    input  logic        clk_i,
    input  logic        reset_i,

    // Pipeline control inputs
    input  logic        stall_ex_i,

    // pc inputs
    input  logic [9:0]  pc_if_i,
    input  logic [9:0]  pc_ex_i,
    input  logic [31:0] pc_target_ex_i,

    // Fetch instruction decode input
    input  logic [1:0]  branch_op_if_i,

    // Branch resolution inputs
    input  logic        pc_src_res_ex_i,
    input  logic        target_match_ex_i,
    input  logic [1:0]  branch_op_ex_i,
    input  logic [1:0]  local_src_ex_i,

    // Predictor outputs
    output logic [1:0]  local_src_if_o,
    output logic        pc_src_pred_if_o,
    output logic [31:0] pred_pc_target_if_o,
    output logic        pred_pc_target_valid_if_o
);

    ghr u_ghr (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Control inputs
        .stall_ex_i                      (stall_ex_i),
        .branch_op_ex_i                  (branch_op_ex_i),
        .pc_src_res_ex_i                 (pc_src_res_ex_i),

        // Control output
        .local_src_o                    (local_src_if_o)
    );


    branching_buffer u_branching_buffer (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Pipeline control inputs
        .stall_ex_i                     (stall_ex_i),

        // pc & control inputs
        .pc_target_ex_i                  (pc_target_ex_i),
        .pc_if_i                         (pc_if_i),
        .pc_ex                           (pc_ex_i),
        .local_src_if_i                  (local_src_if_o),
        .local_src_ex_i                  (local_src_ex_i),
        .branch_op_if_i                  (branch_op_if_i),
        .pc_src_res_ex_i                 (pc_src_res_ex_i),
        .target_match_i                 (target_match_ex_i),
        .branch_op_ex_i                  (branch_op_ex_i),

        // Control outputs
        .pc_src_pred_if_o                (pc_src_pred_if_o),
        .pred_pc_target_if_o             (pred_pc_target_if_o),
        .pred_pc_target_valid_if_o       (pred_pc_target_valid_if_o)
    );

endmodule
