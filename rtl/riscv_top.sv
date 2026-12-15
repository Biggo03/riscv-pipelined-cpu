`timescale 1ns / 1ps
//==============================================================//
//  Module:       riscv_top
//  File:         riscv_top.sv
//  Description:  Instantiation of all modules involved in the system
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        N/A
//==============================================================//

module riscv_top (
    // Clock & reset_i
    (* keep = "true" *) input  logic        clk_i,
    (* keep = "true" *) input  logic        reset_i,

    // Memory outputs
    (* keep = "true" *) output logic [31:0] write_data_mem_o,
    (* keep = "true" *) output logic [31:0] alu_result_mem_o,
    (* keep = "true" *) output logic        mem_write_mem_o
);

    // ----- Pipeline signals -----
    (* keep = "true" *) logic [31:0] pc_if;
    (* keep = "true" *) logic [31:0] instr_if;
    (* keep = "true" *) logic [31:0] read_data_mem;
    (* keep = "true" *) logic [2:0]  width_src_mem;

    // ----- Cache control -----
    (* keep = "true" *) logic        instr_hit_if;
`ifndef NO_ICACHE
    // ----- Instruction memory request -----
    (* keep = "true" *) logic        req_valid;
    (* keep = "true" *) logic        req_ready;
    (* keep = "true" *) logic [31:0] req_addr;
    (* keep = "true" *) logic [3:0]  req_len;

    // ----- Instruction memory response -----
    (* keep = "true" *) logic        resp_valid;
    (* keep = "true" *) logic        resp_ready;
    (* keep = "true" *) logic [63:0] resp_rdata;
    (* keep = "true" *) logic        resp_last;
    (* keep = "true" *) logic        resp_error;

    // ----- Branch/control -----
    (* keep = "true" *) logic        branch_cache_miss;
    (* keep = "true" *) logic [1:0]  branch_op_ex;
`endif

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
`ifndef NO_ICACHE
        .branch_op_ex_o                  (branch_op_ex),
        .branch_cache_miss_o             (branch_cache_miss),
`else
        .branch_op_ex_o                  (),
        .branch_cache_miss_o             (),
`endif
        .mem_write_mem_o                 (mem_write_mem_o)
    );

`ifndef NO_ICACHE
    icache_l1 #( // u_icache_l1 (
        .S                              (32),
        .E                              (4),
        .B                              (64)
    ) u_icache_l1 (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Fetch interface
        .pc_if_i                        (pc_if),
        .branch_cache_miss_i             (branch_cache_miss),
        .branch_op_ex_i                  (branch_op_ex),
        .instr_if_o                     (instr_if),
        .instr_hit_if_o                 (instr_hit_if),

        // Request interface
        .req_valid_o                    (req_valid),
        .req_ready_i                    (req_ready),
        .req_addr_o                     (req_addr),
        .req_len_o                      (req_len),

        // Response interface
        .resp_valid_i                   (resp_valid),
        .resp_ready_o                   (resp_ready),
        .resp_rdata_i                   (resp_rdata),
        .resp_last_i                    (resp_last),
        .resp_error_i                   (resp_error)
    );

    `ifdef SIM
        main_mem_model u_main_mem (
            // Clock & reset_i
            .clk_i                          (clk_i),
            .reset_i                        (reset_i),

            // Request interface
            .req_valid_i                    (req_valid),
            .req_ready_o                    (req_ready),
            .req_addr_i                     (req_addr),
            .req_len_i                      (req_len),

            // Response interface
            .resp_valid_o                   (resp_valid),
            .resp_ready_i                   (resp_ready),
            .resp_rdata_o                   (resp_rdata),
            .resp_last_o                    (resp_last),
            .resp_error_o                   (resp_error)
        );
    `endif

`else
    instr_mem u_instr_mem (
        // Address & data inputs
        .addr                           (pc_if),

        // data outputs
        .rd_o                           (instr_if),

        // Status outputs
        .instr_hit_if_o                  (instr_hit_if),
        .ic_repl_permit_o               ()
    );
`endif

    data_mem u_data_mem (
        // Clock & control inputs
        .clk_i                          (clk_i),
        .WE                             (mem_write_mem_o),
        .width_src                      (width_src_mem),

        // Address & write data inputs
        .A                              (alu_result_mem_o),
        .WD                             (write_data_mem_o),

        // Read data output
        .RD                             (read_data_mem)
    );

endmodule
