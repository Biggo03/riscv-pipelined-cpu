`timescale 1ns / 1ps
//==============================================================//
//  Module:       branching_buffer
//  File:         branching_buffer.sv
//  Description:  Contains and controls local branch predictors
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        Uses pc_ex for corrections, and local predictor updates, uses pc_if_i for fetching predictions
//==============================================================//
`include "control_macros.sv"

module branching_buffer (
    // Clock & reset_i
    input  logic        clk_i,
    input  logic        reset_i,

    // Pipeline control inputs
    input  logic        stall_ex_i,

    // pc inputs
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

    // ----- Memories -----
    (* ram_style = "distributed" *) reg [31:0] buffer_entry [1023:0];
    logic [1023:0] target_valid;
    logic [3:0] lp_outputs [1023:0];

    // ----- Control inputs -----
    logic [4095:0] enable;
    logic [1023:0] local_reset;

    // ----- Generate indices -----
    genvar i;

    //Every group of 4 bits corrosponds to a given pc_ex index
    // Train the counter selected when the EX instruction was fetched.
    assign enable = ((branch_op_ex_i != `NON_BRANCH) & ~stall_ex_i) ? 1'b1 << {pc_ex, local_src_ex_i} : 0;

    generate
        for (i = 0; i < 4096; i = i + 1) begin : g_local_predictors

            // i/4 so have group of 4, i%4 to increment internal entry
            local_predictor u_local_predictor (
                // Clock & reset_i
                .clk_i                          (clk_i),
                .reset_i                        (local_reset[i/4]),

                // Control inputs
                .pc_src_res_ex_i                 (pc_src_res_ex_i),
                .enable_i                        (enable[i]),

                // Predictor output
                .pc_src_pred_o                   (lp_outputs[i/4][i % 4])
            );
        end
    endgenerate

    // Reset direction counters on the same edge that replaces their target.
    always_comb begin
        local_reset = '0;
        if (reset_i) begin
            local_reset = '1;
        end else if (~target_match_i && (branch_op_ex_i != `NON_BRANCH)) begin
            local_reset[pc_ex] = 1'b1;
        end
    end

    always_ff @(posedge clk_i) begin
        // Target storage remains synchronous and retains its contents on reset.
        if (~reset_i && ~target_match_i && (branch_op_ex_i != `NON_BRANCH)) begin
            buffer_entry[pc_ex][31:0] <= pc_target_ex_i;
        end

        if (reset_i)                            target_valid <= '0;
        else if (branch_op_ex_i != `NON_BRANCH) target_valid[pc_ex] <= 1'b1;
    end

    //Fetch stage logic
    assign pc_src_pred_if_o = (branch_op_if_i == `JUMP) ? 1'b1 : lp_outputs[pc_if_i][local_src_if_i];
    assign pred_pc_target_if_o = buffer_entry[pc_if_i][31:0];
    assign pred_pc_target_valid_if_o = target_valid[pc_if_i];

endmodule
