`timescale 1ns / 1ps
//==============================================================//
//  Module:       test_completion_monitor
//  File:         test_completion_monitor.sv
//  Description:  Detects test pass, failure, and cycle timeout
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   MAX_CYCLES - cycle timeout threshold
//
//  Notes:        Completion outputs remain latched until reset.
//==============================================================//
`include "csr_macros.sv"
`include "tb_macros.sv"

module test_completion_monitor #(
    parameter longint unsigned MAX_CYCLES = 500000
) (
    // Clock & reset
    input  logic            clk_i,
    input  logic            reset_i,

    // Timeout input
    input  longint unsigned cycle_cnt_i,

    // Writeback CSR inputs
    input  logic            stall_wb_i,
    input  logic            csr_we_wb_i,
    input  logic [11:0]     csr_addr_wb_i,
    input  logic [31:0]     csr_result_wb_i,

    // Completion outputs
    output logic            test_complete_o,
    output logic            test_timeout_o
);

    always @(negedge clk_i) begin : completion_monitor
        if (reset_i) begin
            test_complete_o <= 1'b0;
            test_timeout_o  <= 1'b0;
        end else if (!test_complete_o) begin
            if (cycle_cnt_i > MAX_CYCLES) begin
                $display("TEST TIMEOUT");
                test_complete_o <= 1'b1;
                test_timeout_o  <= 1'b1;
            end else if (!stall_wb_i && csr_we_wb_i && csr_addr_wb_i == `MTEST_STATUS_ADDR) begin
                if (csr_result_wb_i == `TEST_PASS) begin
                    $display("TEST PASSED");
                    test_complete_o <= 1'b1;
                end else if (csr_result_wb_i == `TEST_FAIL) begin
                    $display("TEST FAILED");
                    test_complete_o <= 1'b1;
                end
            end
        end
    end

endmodule
