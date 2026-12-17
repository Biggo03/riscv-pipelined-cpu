`timescale 1ns / 1ps
//==============================================================//
//  Module:       icache
//  File:         icache.sv
//  Description:  L1 instruction cache with LRU replacement and
//                a read-only ready/valid memory interface
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   S           - number of sets
//                E           - ways per set
//                B           - bytes per line
//                REP_DATA_W  - refill data width in bits
//                BURST_LEN_W - request length field width in bits
//
//  Notes:        The controller selects the refill set. Response
//                data goes directly to the cache sets.
//==============================================================//

module icache #(
    parameter int S = 32,
    parameter int E = 4,
    parameter int B = 64,
    parameter int REP_DATA_W = 64,
    parameter int BURST_LEN_W = 4
) (
    // Clock & reset_i
    input  logic                   clk_i,
    input  logic                   reset_i,

    // Fetch interface
    input  logic [31:0]            pc_if_i,
    input  logic                   branch_cache_miss_i,
    input  logic [1:0]             branch_op_ex_i,
    output logic [31:0]            instr_if_o,
    output logic                   instr_hit_if_o,

    // Request interface
    output logic                   req_valid_o,
    input  logic                   req_ready_i,
    output logic [31:0]            req_addr_o,
    output logic [BURST_LEN_W-1:0] req_len_o,

    // Response interface
    input  logic                   resp_valid_i,
    output logic                   resp_ready_o,
    input  logic [REP_DATA_W-1:0]  resp_rdata_i,
    input  logic                   resp_last_i,
    input  logic                   resp_error_i
);

    localparam int b = $clog2(B);
    localparam int s = $clog2(S);
    localparam int num_tag_bits = 32 - s - b;
    localparam int beats_per_line = B / (REP_DATA_W / 8);
    localparam int beat_index_bits = (beats_per_line > 1) ? $clog2(beats_per_line) : 1;

    // ----- Live lookup -----
    logic [b-1:0]            block;
    logic [s-1:0]            lookup_set;
    logic [num_tag_bits-1:0] lookup_tag;
    logic [S-1:0]            lookup_array;
    logic [S-1:0]            miss_array;
    logic [31:0]             data_array [S-1:0];

    // ----- Refill controls -----
    logic [S-1:0]                replacement_array;
    logic                        refill_start;
    logic [num_tag_bits-1:0]     refill_tag;
    logic [beat_index_bits-1:0]  refill_beat;
    logic                        refill_we;
    logic                        refill_complete;

    assign block      = pc_if_i[b-1:0];
    assign lookup_tag = pc_if_i[31:s+b];
    assign instr_if_o = data_array[lookup_set];

    genvar i;
    generate
        for (i = 0; i < S; i = i + 1) begin : g_sets
            icache_set #(
                .B                              (B),
                .E                              (E),
                .num_tag_bits                   (num_tag_bits),
                .REP_DATA_W                     (REP_DATA_W),
                .READ_DATA_W                    (32)
            ) u_icache_set (
                // Clock & reset_i
                .clk_i                          (clk_i),
                .reset_i                        (reset_i),

                // Control inputs
                .lookup_active_i                (lookup_array[i]),
                .replacement_active_i           (replacement_array[i]),

                // Address & data inputs
                .block_i                        (block),
                .tag_i                          (lookup_tag),
                .rep_word_i                     (resp_rdata_i),

                // Data and status outputs
                .data_o                         (data_array[i]),
                .cache_set_miss_o               (miss_array[i]),

                // Refill interface
                .refill_start_i                 (refill_start),
                .refill_tag_i                   (refill_tag),
                .refill_beat_i                  (refill_beat),
                .refill_we_i                    (refill_we),
                .refill_complete_i              (refill_complete)
            );
        end
    endgenerate

    icache_ctlr #(
        .S                              (S),
        .B                              (B),
        .num_tag_bits                   (num_tag_bits),
        .REP_DATA_W                     (REP_DATA_W),
        .BURST_LEN_W                    (BURST_LEN_W)
    ) u_icache_ctlr (
        // Clock & reset_i
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Control inputs
        .pc_if_i                        (pc_if_i),
        .miss_array_i                   (miss_array),
        .branch_cache_miss_i            (branch_cache_miss_i),
        .branch_op_ex_i                 (branch_op_ex_i),

        // Control outputs
        .lookup_set_o                   (lookup_set),
        .lookup_array_o                 (lookup_array),
        .replacement_array_o            (replacement_array),
        .instr_hit_if_o                  (instr_hit_if_o),
        .ic_repl_permit_o               (),

        // Request interface
        .req_valid_o                    (req_valid_o),
        .req_ready_i                    (req_ready_i),
        .req_addr_o                     (req_addr_o),
        .req_len_o                      (req_len_o),

        // Response interface
        .resp_valid_i                   (resp_valid_i),
        .resp_ready_o                   (resp_ready_o),
        .resp_last_i                    (resp_last_i),
        .resp_error_i                   (resp_error_i),

        // Refill interface
        .refill_start_o                 (refill_start),
        .refill_tag_o                   (refill_tag),
        .refill_beat_o                  (refill_beat),
        .refill_we_o                    (refill_we),
        .refill_complete_o              (refill_complete)
    );
endmodule
