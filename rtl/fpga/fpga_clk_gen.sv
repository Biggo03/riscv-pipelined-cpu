`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_clk_gen
//  File:         fpga_clk_gen.sv
//  Description:  Wraps the Vivado Clocking Wizard to generate the
//                system clock and report clock lock.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        The clk_wiz_0 IP configuration sets the clock rates.
//==============================================================//

module fpga_clk_gen (
    input logic ref_clk_i,
    input logic reset_i,

    output logic sys_clk_o,
    output logic sys_clk_lock_o
);

    clk_wiz_0 clk_wizard (
        .clk_in1 (ref_clk_i),
        .reset   (reset_i),

        .clk_out1 (sys_clk_o),
        .locked   (sys_clk_lock_o)
    );

endmodule
