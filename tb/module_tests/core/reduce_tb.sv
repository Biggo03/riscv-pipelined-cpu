`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "control_macros.sv"

//==============================================================//
//  Module:       reduce_tb
//  File:         reduce_tb.sv
//  Description:  Checks signed and unsigned load widths.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   None.
//
//  Notes:        Directed cases and repeatable randomized inputs.
//==============================================================//
module reduce_tb();

    int seed = 32'h1357_9bdf;
    logic [31:0] base_result, result;
    logic [2:0]  width_src;

    reduce u_DUT (
        .BaseResult  (base_result),
        .width_src_i (width_src),
        .result_o    (result)
    );

    function automatic logic [31:0] reference_reduce(
        input logic [31:0] value, input logic [2:0] width
    );
        case (width)
            `WIDTH_32:  return value;
            `WIDTH_16S: return $signed(value[15:0]);
            `WIDTH_16U: return value[15:0];
            `WIDTH_8S:  return $signed(value[7:0]);
            `WIDTH_8U:  return value[7:0];
            default:    return 'x;
        endcase
    endfunction

    task automatic check_word(input logic [31:0] value);
        logic [31:0] expected;
        base_result = value;
        for (int width = 0; width < 8; width++) begin
            width_src = width[2:0];
            expected = reference_reduce(value, width_src);
            #1;
            if (result !== expected)
                $fatal(1, "width=%b input=%h expected=%h got=%h", width_src, value, expected, result);
        end
    endtask

    initial begin
        dump_setup;
        check_word(0);
        check_word('1);
        check_word(32'hffff_0000);
        check_word(32'h0000_ffff);
        check_word(32'h0000_7fff);
        check_word(32'h0000_8000);

        // Exercise every byte with opposite byte and halfword sign bits.
        for (int i = 0; i < 256; i++)
            check_word(32'ha5a5_0000 | ((i < 128) ? 32'hff00 : 0) | i);

        repeat (256) check_word($random(seed));
        $display("TEST PASSED");
        $finish;
    end
endmodule
