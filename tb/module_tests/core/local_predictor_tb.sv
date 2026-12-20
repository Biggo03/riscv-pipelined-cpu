`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "tb_macros.sv"

//==============================================================//
//  Module:       local_predictor_tb
//  File:         local_predictor_tb.sv
//  Description:  Checks each saturating counter transition for
//                taken and not-taken branch outcomes.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//==============================================================//
module local_predictor_tb;
    localparam logic [1:0] SU = 2'b00;
    localparam logic [1:0] WU = 2'b01;
    localparam logic [1:0] WT = 2'b10;
    localparam logic [1:0] ST = 2'b11;

    logic [1:0] present_pred_state;
    logic       pc_src_res_ex;
    logic [1:0] next_pred_state;
    int error_cnt = 0;

    local_predictor u_local_predictor (
        .present_pred_state_i (present_pred_state),
        .pc_src_res_ex_i      (pc_src_res_ex),
        .next_pred_state_o    (next_pred_state)
    );

    task automatic check_transition(
        input logic [1:0] current,
        input logic       taken,
        input logic [1:0] expected
    );
        present_pred_state = current;
        pc_src_res_ex = taken;
        #1;
        `CHECK(next_pred_state === expected,
               "Incorrect next state from %b with taken=%b", current, taken)
    endtask

    initial begin
        dump_setup;

        check_transition(SU, 1'b0, SU);
        check_transition(SU, 1'b1, WU);
        check_transition(WU, 1'b0, SU);
        check_transition(WU, 1'b1, WT);
        check_transition(WT, 1'b0, WU);
        check_transition(WT, 1'b1, ST);
        check_transition(ST, 1'b0, WT);
        check_transition(ST, 1'b1, ST);

        if (error_cnt == 0) $display("TEST PASSED");
        else                $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end
endmodule
