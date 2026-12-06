`timescale 1ns / 1ps
//==============================================================//
//  Module:       branch_trace_monitor
//  File:         branch_trace_monitor.sv
//  Description:  Writes a CSV trace of resolving branches
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        Samples EX before rising-edge pipeline updates.
//==============================================================//
`include "control_macros.sv"

module branch_trace_monitor (
    // Clock & reset
    input logic                  clk_i,
    input logic                  reset_i,

    // Trace timestamp
    input longint unsigned       cycle_cnt_i,

    // Branch resolution inputs
    input logic [31:0]           pc_ex_i,
    input logic                  valid_ex_i,
    input logic                  stall_ex_i,
    input logic [1:0]            pc_src_i,
    input logic [1:0]            branch_op_ex_i,
    input logic                  pc_src_pred_ex_i,
    input logic                  pc_src_res_ex_i,
    input logic                  target_match_ex_i
);

    int branch_trace_handle;

    initial begin : branch_trace_setup
        branch_trace_handle = $fopen({`DUMP_PATH, "/branch_trace.csv"}, "w");
        if (branch_trace_handle == 0)
            $fatal(1, "Could not open branch_trace.csv");
        $fdisplay(branch_trace_handle, "cycle,pc,branch_type,predicted_taken,actual_taken,target_match,mispredict");
    end

    // Sample the resolving branch before rising-edge pipeline updates.
    always @(posedge clk_i) begin : branch_trace_monitor
        string branch_type;
        if (!reset_i && valid_ex_i && !stall_ex_i &&
            (branch_op_ex_i == `BRANCH || branch_op_ex_i == `JUMP)) begin
            branch_type = (branch_op_ex_i == `BRANCH) ? "conditional" : "unconditional";
            $fdisplay(branch_trace_handle, "%0d,0x%08h,%s,%b,%b,%b,%b",
                      cycle_cnt_i, pc_ex_i, branch_type, pc_src_pred_ex_i,
                      pc_src_res_ex_i, target_match_ex_i, pc_src_i[1]);
        end
    end

    final begin : branch_trace_close
        if (branch_trace_handle != 0) $fclose(branch_trace_handle);
    end

endmodule
