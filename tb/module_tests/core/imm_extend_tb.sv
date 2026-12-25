`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "control_macros.sv"

//==============================================================//
//  Module:       imm_extend_tb
//  File:         imm_extend_tb.sv
//  Description:  Checks RV32 immediate decoding for all six formats.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   None.
//
//  Notes:        Directed cases and repeatable randomized inputs.
//==============================================================//
module imm_extend_tb();

    int seed = 32'h1357_9bdf;
    logic [31:7] instr;
    logic [2:0]  imm_src;
    logic [31:0] imm_ext;

    imm_extend u_DUT (
        .instr_i   (instr),
        .imm_src_i (imm_src),
        .imm_ext_o (imm_ext)
    );

    // Encode the immediate and leave unrelated instruction fields as noise.
    function automatic logic [31:7] encode_imm(
        input logic [2:0] src, input logic [31:0] value, noise
    );
        logic [31:7] bits;
        bits = noise[31:7];
        case (src)
            `I_EXT:   bits[31:20] = value[11:0];
            `S_EXT:   {bits[31:25], bits[11:7]} = value[11:0];
            `B_EXT:   {bits[31], bits[30:25], bits[11:8], bits[7]} =
                          {value[12], value[10:5], value[4:1], value[11]};
            `J_EXT:   bits[31:12] = {value[20], value[10:1], value[11], value[19:12]};
            `U_EXT:   bits[31:12] = value[31:12];
            `CSR_EXT: bits[19:15] = value[4:0];
        endcase
        return bits;
    endfunction

    function automatic logic [31:0] reference_imm(
        input logic [2:0] src, input logic [31:0] value
    );
        case (src)
            `I_EXT, `S_EXT: return $signed(value[11:0]);
            `B_EXT:         return $signed({value[12:1], 1'b0});
            `J_EXT:         return $signed({value[20:1], 1'b0});
            `U_EXT:         return value & 32'hffff_f000;
            `CSR_EXT:       return value & 31;
            default:        return 0;
        endcase
    endfunction

    task automatic check_value(input logic [31:0] value);
        logic [31:0] expected;
        for (int src = 0; src < 8; src++) begin
            imm_src = src[2:0];
            instr = encode_imm(imm_src, value, $random(seed));
            expected = reference_imm(imm_src, value);
            #1;
            if (imm_ext !== expected)
                $fatal(1, "src=%b instr[31:7]=%h expected=%h got=%h", imm_src, instr, expected, imm_ext);
        end
    endtask

    initial begin
        dump_setup;
        check_value(0);
        check_value('1);
        check_value(2047);
        check_value(-2048);
        check_value(4094);
        check_value(-4096);
        check_value(1048574);
        check_value(-1048576);

        // Walk each immediate bit and cover all CSR immediate values.
        for (int i = 0; i < 32; i++) begin
            check_value(32'b1 << i);
            check_value(i);
        end

        repeat (256) check_value($random(seed));
        $display("TEST PASSED");
        $finish;
    end
endmodule
