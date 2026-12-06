`timescale 1ns / 1ps
//==============================================================//
//  Module:       csr_decoder
//  File:         csr_decoder.sv
//  Description:  Decodes CSR operations, sources, and write enables
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        N/A
//==============================================================//
`include "control_macros.sv"
`include "instr_macros.sv"

module csr_decoder (
    // Instruction decode inputs
    input  logic [6:0] op_i,
    input  logic [2:0] funct3_i,
    input  logic [4:0] rs1_i,

    // Control outputs
    output logic [1:0] csr_control_o,
    output logic       csr_src_o,
    output logic       csr_we_o
);

    always_comb begin
        casez(funct3_i)
            3'b?01:      csr_control_o = `CSR_PASS;
            3'b?10:      csr_control_o = `CSR_SET;
            3'b?11:      csr_control_o = `CSR_CLEAR;
            default:     csr_control_o = `CSR_NA;
        endcase

        casez(funct3_i)
            3'b0??:       csr_src_o = `CSR_SRC_REG;
            3'b1??:       csr_src_o = `CSR_SRC_IMM;
            default:      csr_src_o = `CSR_SRC_NA;
        endcase
    end

    always_comb begin
        if (op_i == `CSR_OP) begin
            casez(funct3_i)
                3'b?01: csr_we_o = `WRITE_CSR;
                3'b?1?: begin
                    if (rs1_i != 5'b0) csr_we_o = `WRITE_CSR;
                    else               csr_we_o = `NO_WRITE_CSR;
                end
                default: csr_we_o = `NO_WRITE_CSR;
            endcase
        end else begin
            csr_we_o = `NO_WRITE_CSR;
        end
    end

endmodule
