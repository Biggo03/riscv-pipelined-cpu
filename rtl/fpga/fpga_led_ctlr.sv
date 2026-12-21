`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_led_ctlr
//  File:         fpga_led_ctlr.sv
//  Description:  Drives four LEDs from FPGA clock and reset status
//                and the processor test status CSR.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        LEDs 0 through 3 indicate clock ready, system reset,
//                test failure, and test pass, respectively.
//==============================================================//

`include "test_status_macros.sv"

module fpga_led_ctlr (
    input  logic        sys_clk_ready_i,
    input  logic        sys_reset_i,
    input  logic [31:0] test_status_i,

    output logic [3:0]  led_o
);

    assign led_o[0] = sys_clk_ready_i;
    assign led_o[1] = sys_reset_i;

    assign led_o[2] = (test_status_i == `TEST_FAIL);
    assign led_o[3] = (test_status_i == `TEST_PASS);

endmodule
