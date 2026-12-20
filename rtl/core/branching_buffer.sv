`timescale 1ns / 1ps
//==============================================================//
//  Module:       branching_buffer
//  File:         branching_buffer.sv
//  Description:  Stores branch targets and history-selected
//                direction counters
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        Combinational IF reads and synchronous EX updates.
//==============================================================//
`include "control_macros.sv"

module branching_buffer (
    // Clock & reset
    input  logic        clk_i,
    input  logic        reset_i,

    // Pipeline control inputs
    input  logic        stall_ex_i,

    // PC inputs
    input  logic [31:0] pc_target_ex_i,
    input  logic [9:0]  pc_if_i,
    input  logic [9:0]  pc_ex,

    // Control inputs
    input  logic [1:0]  local_src_if_i,
    input  logic [1:0]  local_src_ex_i,
    input  logic [1:0]  branch_op_if_i,
    input  logic        pc_src_res_ex_i,
    input  logic        target_match_i,
    input  logic [1:0]  branch_op_ex_i,

    // Branch predictor outputs
    output logic        pc_src_pred_if_o,
    output logic [31:0] pred_pc_target_if_o,
    output logic        pred_pc_target_valid_if_o
);

    // ----- Predictor defaults -----
    localparam logic [1:0] LP_RESET_STATE = 2'b01;
    localparam logic [7:0] LP_RESET_ROW   = {4{LP_RESET_STATE}};

    // ----- Target storage -----
    (* ram_style = "distributed" *) reg [31:0] buffer_entry [1023:0];
    logic [1023:0] target_valid;

    // ----- Direction counter storage -----
    logic [7:0]    lp_data [1023:0];
    logic [1023:0] lp_valid;

    // ----- Update controls and counter data -----
    logic       target_update;
    logic       lp_we;
    logic [1:0] present_pred_state;
    logic [1:0] next_pred_state;
    logic [7:0] lp_write_data;

    // ----- EX update controls -----
    assign lp_we         = ~reset_i && ~stall_ex_i && (branch_op_ex_i != `NON_BRANCH);
    assign target_update = ~reset_i && ~target_match_i && (branch_op_ex_i != `NON_BRANCH);

    // ----- EX counter read and training data -----
    // Use the history saved when the EX instruction was fetched.
    assign present_pred_state = lp_valid[pc_ex]
                              ? lp_data[pc_ex][2*local_src_ex_i + 1 -: 2]
                              : LP_RESET_STATE;

    always_comb begin
        // Invalid rows represent four weakly not-taken counters.
        lp_write_data = lp_valid[pc_ex] ? lp_data[pc_ex] : LP_RESET_ROW;
        lp_write_data[2*local_src_ex_i + 1 -: 2] = next_pred_state;
    end

    // ----- Target updates -----
    always_ff @(posedge clk_i) begin
        // Target RAM retains its contents on reset; validity is cleared.
        if (target_update) begin
            buffer_entry[pc_ex][31:0] <= pc_target_ex_i;
        end

        if (reset_i) begin
            target_valid <= '0;
        end else if (branch_op_ex_i != `NON_BRANCH) begin
            target_valid[pc_ex] <= 1'b1;
        end
    end

    // ----- Direction counter updates -----
    always_ff @(posedge clk_i) begin
        // Target replacement resets all histories, including during an EX stall.
        if (target_update) begin
            lp_data[pc_ex] <= LP_RESET_ROW;
        end else if (lp_we) begin
            lp_data[pc_ex] <= lp_write_data;
        end

        if (reset_i) begin
            lp_valid <= '0;
        end else if (lp_we) begin
            lp_valid[pc_ex] <= 1'b1;
        end
    end

    // ----- IF prediction and target reads -----
    assign pc_src_pred_if_o = (branch_op_if_i == `JUMP)
                           ? 1'b1
                           : (lp_valid[pc_if_i] & lp_data[pc_if_i][2*local_src_if_i + 1]);
    assign pred_pc_target_if_o       = buffer_entry[pc_if_i][31:0];
    assign pred_pc_target_valid_if_o = target_valid[pc_if_i];

    // ----- Counter next-state logic -----
    local_predictor u_local_predictor (
        // Current state and branch outcome
        .present_pred_state_i            (present_pred_state),
        .pc_src_res_ex_i                 (pc_src_res_ex_i),

        // Next state
        .next_pred_state_o               (next_pred_state)
    );

endmodule
