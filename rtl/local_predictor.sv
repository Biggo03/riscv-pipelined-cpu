`timescale 1ns / 1ps
//==============================================================//
//  Module:       local_predictor
//  File:         local_predictor.sv
//  Description:  State machine that updates based on if a branch is taken or untaken
// Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        Signal intended to be active only if the branch index is active
//==============================================================//

module local_predictor (
    input logic [1:0]  present_pred_state_i,
    input logic        pc_src_res_ex_i,

    output logic [1:0] next_pred_state_o
);

    // ----- Branch predictor states -----
    typedef enum logic [1:0] {
        ST = 2'b11,
        WT = 2'b10,
        WU = 2'b01,
        SU = 2'b00
    } pred_state_t;

    // Next state logic
    always_comb begin : next_state_logic
        unique case (present_pred_state_i)
            ST: begin
                if (pc_src_res_ex_i) next_pred_state_o = ST;
                else                 next_pred_state_o = WT;
            end
            WT: begin
                if (pc_src_res_ex_i) next_pred_state_o = ST;
                else                 next_pred_state_o = WU;
            end
            WU: begin
                if (pc_src_res_ex_i) next_pred_state_o = WT;
                else                 next_pred_state_o = SU;
            end
            SU: begin
                if (pc_src_res_ex_i) next_pred_state_o = WU;
                else                 next_pred_state_o = SU;
            end
            default: next_pred_state_o = present_pred_state_i; // Should never hit
        endcase
    end

endmodule
