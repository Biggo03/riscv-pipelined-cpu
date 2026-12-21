`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_top
//  File:         fpga_top.sv
//  Description:  Integrates the RISC-V processor with FPGA clock,
//                reset, and status LED logic.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        The board reference clock feeds the clock generator.
//                The user reset input is active high.
//==============================================================//

module fpga_top(
    input  logic       ref_clk_i,
    input  logic       user_reset_i,

    output logic [3:0] led_o
);

    logic sys_clk;
    logic sys_clk_lock;
    logic sys_clk_ready;

    logic clk_reset;
    logic sys_reset;

    logic [31:0] test_status;

    fpga_clk_gen u_clk_gen (
        .ref_clk_i      (ref_clk_i),
        .reset_i        (clk_reset),

        .sys_clk_o      (sys_clk),
        .sys_clk_lock_o (sys_clk_lock)
    );

    fpga_reset_ctlr u_fpga_reset_ctlr (
        .ref_clk_i      (ref_clk_i),

        .sys_clk_i      (sys_clk),
        .sys_clk_lock_i (sys_clk_lock),

        .reset_btn_i    (user_reset_i),

        .clk_reset_o     (clk_reset),
        .sys_reset_o     (sys_reset),
        .sys_clk_ready_o (sys_clk_ready)
    );

    fpga_led_ctlr u_fpga_led_ctlr (
        .sys_clk_ready_i (sys_clk_ready),
        .sys_reset_i     (sys_reset),
        .test_status_i   (test_status),

        .led_o           (led_o)
    );

    riscv_top u_riscv_top (
        .clk_i              (sys_clk),
        .reset_i            (sys_reset),

        .write_data_mem_o   (),
        .alu_result_mem_o   (),
        .mem_write_mem_o    (),
        .csr_test_status_o  (test_status)
    );

endmodule
