`timescale 1ns / 1ps
//==============================================================//
//  Module:       csr_decoder_tb
//  File:         csr_decoder_tb.sv
//  Description:  Checks CSR write enables for opcodes and source fields
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        Covers all opcode, funct3, and rs1/zimm combinations
//==============================================================//
`include "control_macros.sv"
`include "instr_macros.sv"

module csr_decoder_tb;
    logic [6:0] op;
    logic [2:0] funct3;
    logic [4:0] rs1;
    logic [1:0] csr_control;
    logic       csr_src;
    logic       csr_we;
    logic       expected_we;

    csr_decoder u_csr_decoder (
        // Instruction decode inputs
        .op_i                           (op),
        .funct3_i                       (funct3),
        .rs1_i                          (rs1),

        // Control outputs
        .csr_control_o                  (csr_control),
        .csr_src_o                      (csr_src),
        .csr_we_o                       (csr_we)
    );

    initial begin
        for (int opcode = 0; opcode < 128; opcode++) begin
            for (int operation = 0; operation < 8; operation++) begin
                for (int source = 0; source < 32; source++) begin
                    op = 7'(opcode);
                    funct3 = 3'(operation);
                    rs1 = 5'(source);
                    expected_we = 0;
                    if (opcode == `CSR_OP) begin
                        case (operation)
                            1, 5:       expected_we = 1; // CSRRW/CSRRWI always write.
                            2, 3, 6, 7: expected_we = (source != 0);
                            default:    expected_we = 0;
                        endcase
                    end
                    #1;
                    assert(csr_we === expected_we)
                        else $fatal(1, "Incorrect CSR write enable: op=%h funct3=%b rs1/zimm=%0d", op, funct3, rs1);
                    assert(csr_src === ((operation < 4) ? `CSR_SRC_REG : `CSR_SRC_IMM))
                        else $fatal(1, "Incorrect CSR operand source");
                    case (operation)
                        1, 5: assert(csr_control === `CSR_PASS) else $fatal(1, "Incorrect CSR write operation");
                        2, 6: assert(csr_control === `CSR_SET) else $fatal(1, "Incorrect CSR set operation");
                        3, 7: assert(csr_control === `CSR_CLEAR) else $fatal(1, "Incorrect CSR clear operation");
                        default: assert(csr_control === `CSR_NA) else $fatal(1, "Incorrect default CSR operation");
                    endcase
                end
            end
        end
        $display("TEST PASSED");
        $finish;
    end
endmodule
