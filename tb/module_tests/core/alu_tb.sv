`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "control_macros.sv"

//==============================================================//
//  Module:       alu_tb
//  File:         alu_tb.sv
//  Description:  Checks all RV32 ALU operations and NZCV flags.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   None.
//
//  Notes:        Directed cases and repeatable randomized inputs.
//==============================================================//
module alu_tb();

    int seed = 32'h1357_9bdf;
    logic [31:0] a, b, result;
    logic [3:0]  control, nzcv;

    alu u_DUT (
        .alu_control_i (control),
        .A             (a),
        .B             (b),
        .alu_result_o  (result),
        .neg_flag_o    (nzcv[3]),
        .zero_flag_o   (nzcv[2]),
        .carry_flag_o  (nzcv[1]),
        .v_flag_o      (nzcv[0])
    );

    function automatic logic [35:0] reference_alu(
        input logic [3:0] op, input logic [31:0] x, y
    );
        logic signed [32:0] wide;
        logic [31:0] value;
        logic carry, overflow;

        carry = 0;
        overflow = 0;
        case (op)
            `ALU_ADD, `ALU_SUB: begin
                if (op == `ALU_ADD) wide = $signed(x) + $signed(y);
                else                wide = $signed(x) - $signed(y);
                value = wide[31:0];
                carry = (op == `ALU_ADD) ? (value < x) : (x >= y);
                overflow = wide[32] != wide[31];
            end
            `ALU_SLT:  value = $signed(x) < $signed(y);
            `ALU_SLTU: value = x < y;
            `ALU_AND:  value = x & y;
            `ALU_OR:   value = x | y;
            `ALU_XOR:  value = x ^ y;
            `ALU_SLL:  value = x << (y % 32);
            `ALU_SRL:  value = x >> (y % 32);
            `ALU_SRA:  value = $signed(x) >>> (y % 32);
            default:   $fatal(1, "Unsupported ALU operation %b", op);
        endcase
        return {value, value[31], value == 0, carry, overflow};
    endfunction

    task automatic check_pair(input logic [31:0] x, y);
        logic [35:0] expected;
        a = x;
        b = y;
        // Supported encodings span 0 through 9.
        for (int op = 0; op <= `ALU_SUB; op++) begin
            control = op[3:0];
            expected = reference_alu(control, x, y);
            #1;
            if ({result, nzcv} !== expected)
                $fatal(1, "op=%b a=%h b=%h expected result/NZCV=%h/%b got %h/%b",
                       control, a, b, expected[35:4], expected[3:0], result, nzcv);
        end
    endtask

    initial begin
        dump_setup;
        // Equality, carry, borrow and both signed overflow directions.
        check_pair(0, 0);
        check_pair(0, 1);
        check_pair('1, 1);
        check_pair(32'h7fff_ffff, 1);
        check_pair(32'h8000_0000, 1);
        check_pair(32'h8000_0000, 32'h8000_0000);
        check_pair(32'h7fff_ffff, '1);
        check_pair(32'h8000_0000, 32'h7fff_ffff);
        check_pair(32'haaaa_aaaa, 32'h5555_5555);

        // Shift amounts wrap at 32, including when upper bits are set.
        for (int shift = 0; shift < 32; shift++)
            check_pair(32'h8000_0001, 32'hffff_ffe0 | shift);

        repeat (256) check_pair($random(seed), $random(seed));
        $display("TEST PASSED");
        $finish;
    end
endmodule
