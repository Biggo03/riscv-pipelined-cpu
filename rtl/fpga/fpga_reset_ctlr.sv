`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_reset_ctlr
//  File:         fpga_reset_ctlr.sv
//  Description:  Connects MMCM lock recovery to system reset sequencing.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   SYS_RST_CYCLES   - sys_clk_i cycles to hold reset
//                                   after the synchronized request clears
//                LOCK_QUAL_CYCLES - ref_clk_i cycles to qualify MMCM lock
//                MMCM_RST_CYCLES  - ref_clk_i cycles to assert MMCM reset
//
//  Notes:        Both reset outputs are active high.
//==============================================================//

module fpga_reset_ctlr #(
    parameter int SYS_RST_CYCLES   = 8,
    parameter int LOCK_QUAL_CYCLES = 2,
    parameter int MMCM_RST_CYCLES  = 4
) (
    input logic ref_clk_i,
    input logic sys_clk_i,
    input logic sys_clk_lock_i,

    input logic reset_btn_i,

    output logic clk_reset_o,
    output logic sys_reset_o,
    output logic sys_clk_ready_o
);

    logic sys_clk_ready;
    logic lock_lost;

    assign sys_clk_ready_o = sys_clk_ready;

    fpga_sys_reset_ctlr #(
        .SYS_RST_CYCLES (SYS_RST_CYCLES)
    ) u_fpga_sys_reset_ctlr (
        .sys_clk_i       (sys_clk_i),
        .reset_btn_i     (reset_btn_i),
        .sys_clk_ready_i (sys_clk_ready),
        .lock_lost_i     (lock_lost),
        .sys_reset_o     (sys_reset_o)
    );

    fpga_clock_reset_ctlr #(
        .LOCK_QUAL_CYCLES (LOCK_QUAL_CYCLES),
        .MMCM_RST_CYCLES  (MMCM_RST_CYCLES)
    ) u_fpga_clock_reset_ctlr (
        .ref_clk_i       (ref_clk_i),
        .sys_clk_lock_i  (sys_clk_lock_i),
        .clk_reset_o     (clk_reset_o),
        .sys_clk_ready_o (sys_clk_ready),
        .lock_lost_o     (lock_lost)
    );

endmodule
