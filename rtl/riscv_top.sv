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
    (* keep = "true" *) logic        instr_hit_if;
    (* keep = "true" *) logic        branch_cache_miss;
    (* keep = "true" *) logic [1:0]  branch_op_ex;

    pipelined_riscv_core u_pipelined_riscv_core (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Instruction fetch inputs
        .instr_if_i                     (instr_if),
        .instr_hit_if_i                 (instr_hit_if),

        // Memory inputs
        .read_data_mem_i                (read_data_mem),

        // pc outputs
        .pc_if_o                        (pc_if),

        // ALU & memory outputs
        .alu_result_mem_o                (alu_result_mem_o),
        .write_data_mem_o                (write_data_mem_o),

        // Control outputs
        .width_src_mem_o                 (width_src_mem),
        .branch_op_ex_o                  (branch_op_ex),
        .branch_cache_miss_o             (branch_cache_miss),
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
        .branch_cache_miss_i             (branch_cache_miss),
        .branch_op_ex_i                  (branch_op_ex),
        .instr_if_o                     (instr_if),
        .instr_hit_if_o                 (instr_hit_if),

        // Data memory
        .alu_result_mem_i                (alu_result_mem_o),
        .write_data_mem_i                (write_data_mem_o),
        .width_src_mem_i                 (width_src_mem),
        .mem_write_mem_i                 (mem_write_mem_o),
        .read_data_mem_o                 (read_data_mem)
    );

endmodule
