`timescale 1ns / 1ps
//==============================================================//
//  Module:       riscv_top
//  File:         riscv_top.sv
//  Description:  Connects the processor core to the memory subsystem
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   MEM_DATA_W - instruction backing-memory entry width
//                MEM_SIZE   - instruction backing-memory capacity in bytes
//
//  Notes:        N/A
//==============================================================//

`include "configuration_macros.sv"

module riscv_top #(
    parameter int MEM_DATA_W = `MEM_DATA_W,
    parameter int MEM_SIZE   = `MEM_SIZE
) (
    // Clock & reset_i
    (* keep = "true" *) input  logic        clk_i,
    (* keep = "true" *) input  logic        reset_i,

    // Memory outputs
    (* keep = "true" *) output logic [31:0] write_data_mem_o,
    (* keep = "true" *) output logic [31:0] alu_result_mem_o,
    (* keep = "true" *) output logic        mem_write_mem_o,

    // Test status
    output logic [31:0] csr_test_status_o
);

    // ----- Pipeline signals -----
    (* keep = "true" *) logic [31:0] pc_if;
    (* keep = "true" *) logic [31:0] instr_if;
    (* keep = "true" *) logic [31:0] read_data_mem;
    (* keep = "true" *) logic [2:0]  width_src_mem;

    // ----- Cache control -----
    (* keep = "true" *) logic        instr_lookup_hit;
    (* keep = "true" *) logic        instr_refill_permit;

    pipelined_riscv_core u_pipelined_riscv_core (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Instruction fetch inputs
        .instr_if_i                     (instr_if),
        .instr_lookup_hit_i             (instr_lookup_hit),

        // Memory inputs
        .read_data_mem_i                (read_data_mem),

        // pc outputs
        .pc_if_o                        (pc_if),

        // ALU & memory outputs
        .alu_result_mem_o                (alu_result_mem_o),
        .write_data_mem_o                (write_data_mem_o),

        // Control outputs
        .width_src_mem_o                 (width_src_mem),
        .instr_refill_permit_o          (instr_refill_permit),
        .mem_write_mem_o                 (mem_write_mem_o),

        // Test status
        .csr_test_status_o               (csr_test_status_o)
    );

    mem_top #(
        .MEM_DATA_W                     (MEM_DATA_W),
        .MEM_SIZE                       (MEM_SIZE)
    ) u_mem_top (
        // Clock & reset
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Instruction fetch
        .pc_if_i                        (pc_if),
        .instr_refill_permit_i          (instr_refill_permit),
        .instr_if_o                     (instr_if),
        .instr_lookup_hit_o             (instr_lookup_hit),

        // Data memory
        .alu_result_mem_i                (alu_result_mem_o),
        .write_data_mem_i                (write_data_mem_o),
        .width_src_mem_i                 (width_src_mem),
        .mem_write_mem_i                 (mem_write_mem_o),
        .read_data_mem_o                 (read_data_mem)
    );

endmodule
