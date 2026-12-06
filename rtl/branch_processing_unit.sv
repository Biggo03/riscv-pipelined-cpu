`timescale 1ns / 1ps
//==============================================================//
//  Module:       branch_processing_unit
//  File:         branch_processing_unit.sv
//  Description:  Unit encapsulating all modules related to branching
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
`include "instr_macros.sv"

module branch_processing_unit (
        // Clock & reset_i
        input  logic        clk_i,
        input  logic        reset_i,

        // Status flag inputs
        input  logic        neg_flag_i,
        input  logic        zero_flag_i,
        input  logic        carry_flag_i,
        input  logic        v_flag_i,

        // Pipeline control inputs
        input  logic        stall_ex_i,

        // Instruction decode inputs
        input  logic [2:0]  funct3_ex_i,
        input  logic [1:0]  branch_op_ex_i,
        input  logic [31:0] instr_if_i,

        // pc inputs
        input  logic [9:0]  pc_if_i,
        input  logic [9:0]  pc_ex_i,
        input  logic [31:0] pc_target_ex_i,

        // Branch predictor inputs
        input  logic        target_match_ex_i,
        input  logic        pc_src_pred_ex_i,
        input  logic [1:0]  local_src_ex_i,

        // Control outputs
        output logic [1:0]  pc_src_o,

        // Branch predictor outputs
        output logic [1:0]  local_src_if_o,
        output logic [31:0] pred_pc_target_if_o,
        output logic        pc_src_pred_if_o
    );

    logic [1:0] branch_op_if;
    logic       pc_src_res_ex;
    logic       pc_src_pred_raw_if;
    logic       pred_pc_target_valid_if;

    always_comb begin
        case(instr_if_i[6:0])
            `JAL_OP, `JALR_OP: branch_op_if = `JUMP;
            `B_TYPE_OP:        branch_op_if = `BRANCH;
            default:           branch_op_if = `NON_BRANCH;
        endcase
    end

    // Fetch and pipeline metadata use the same prediction with a known target.
    assign pc_src_pred_if_o = pc_src_pred_raw_if & pred_pc_target_valid_if;

    branch_resolution_unit u_branch_resolution_unit (
        // Instruction decode inputs
        .funct3_i                       (funct3_ex_i),
        .branch_op_i                    (branch_op_ex_i),

        // Status flag inputs
        .neg_flag_i                     (neg_flag_i),
        .zero_flag_i                    (zero_flag_i),
        .carry_flag_i                   (carry_flag_i),
        .v_flag_i                       (v_flag_i),

        // Resolution output
        .pc_src_res_o                   (pc_src_res_ex)
    );

    branch_predictor u_branch_predictor (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Pipeline control inputs
        .stall_ex_i                      (stall_ex_i),

        // Fetch instruction decode input
        .branch_op_if_i                  (branch_op_if),

        // pc inputs
        .pc_if_i                         (pc_if_i),
        .pc_ex_i                         (pc_ex_i),
        .pc_target_ex_i                  (pc_target_ex_i),

        // Branch resolution inputs
        .pc_src_res_ex_i                 (pc_src_res_ex),
        .target_match_ex_i               (target_match_ex_i),
        .branch_op_ex_i                  (branch_op_ex_i),
        .local_src_ex_i                  (local_src_ex_i),

        // Predictor outputs
        .local_src_if_o                  (local_src_if_o),
        .pc_src_pred_if_o                (pc_src_pred_raw_if),
        .pred_pc_target_if_o             (pred_pc_target_if_o),
        .pred_pc_target_valid_if_o       (pred_pc_target_valid_if)
    );

    branch_control_unit u_branch_control_unit (
        // Instruction decode inputs
        .op_if_i                         (instr_if_i[6:5]),

        // Predictor inputs
        .pc_src_pred_if_i                (pc_src_pred_if_o),
        .pc_src_pred_ex_i                (pc_src_pred_ex_i),

        // Branch resolution inputs
        .branch_op_ex_i                  (branch_op_ex_i),
        .target_match_ex_i               (target_match_ex_i),
        .pc_src_res_ex_i                 (pc_src_res_ex),

        // Control output
        .pc_src_o                       (pc_src_o)
    );

endmodule
