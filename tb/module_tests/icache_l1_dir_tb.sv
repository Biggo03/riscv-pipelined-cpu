`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "control_macros.sv"
`include "tb_macros.sv"

//==============================================================//
//  Module:       icache_l1_dir_tb
//  File:         icache_l1_dir_tb.sv
//  Description:  Testbench for the icache_l1 module.
//
//                 This testbench verifies:
//                   - Ready/valid refills across all sets and ways
//                   - Request backpressure, response gaps, and fetch redirects
//                   - Hit-path reread correctness after initialization
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   S, E, B - cache geometry used by the test.
//
//  Notes:        This test focuses on directory-level integration.
//                Set-level behavior is assumed to be covered by dedicated tests.
//==============================================================//
module icache_l1_dir_tb;
    localparam int S = 32;
    localparam int E = 4;
    localparam int B = 64;
    localparam int WORDS_PER_LINE = B / 4;
    localparam int BEATS_PER_LINE = B / 8;
    localparam int BURST_LEN_W = 4;

    logic clk = 0;
    logic reset = 1;
    logic branch_cache_miss = 0;
    logic [31:0] pc_if = 0;
    logic [31:0] instr_if;
    logic instr_hit_if;

    logic req_valid;
    logic req_ready = 0;
    logic [31:0] req_addr;
    logic [BURST_LEN_W-1:0] req_len;
    logic resp_valid = 0;
    logic resp_ready;
    logic [63:0] resp_rdata = 0;
    logic resp_last = 0;
    int error_cnt = 0;

    icache_l1 #(
        .S                      (S),
        .E                      (E),
        .B                      (B),
        .BURST_LEN_W            (BURST_LEN_W)
    ) u_DUT (
        .clk_i                  (clk),
        .reset_i                (reset),
        .pc_if_i                (pc_if),
        .branch_cache_miss_i    (branch_cache_miss),
        .branch_op_ex_i         (`NON_BRANCH),
        .instr_if_o             (instr_if),
        .instr_hit_if_o         (instr_hit_if),
        .req_valid_o            (req_valid),
        .req_ready_i            (req_ready),
        .req_addr_o             (req_addr),
        .req_len_o              (req_len),
        .resp_valid_i           (resp_valid),
        .resp_ready_o           (resp_ready),
        .resp_rdata_i           (resp_rdata),
        .resp_last_i            (resp_last),
        .resp_error_i           (1'b0)
    );

    always #5 clk = ~clk;

    function automatic logic [31:0] line_address(input int set_index, input int way);
        return 32'((way * S + set_index) * B);
    endfunction

    function automatic logic [31:0] memory_word(input logic [31:0] byte_address);
        return 32'hCAFE0000 ^ byte_address;
    endfunction

    task automatic refill_line(input logic [31:0] line_base, input bit redirect);
        logic [31:0] accepted_addr;
        logic [31:0] beat_addr;
        int accepted_beats;

        // Miss at a nonzero offset to check request alignment.
        pc_if = line_base + 4;
        #1;
        `CHECK(instr_hit_if === 1'b0, "Expected a cold miss for PC %h", pc_if)

        wait (req_valid === 1'b1);
        repeat (2) begin
            @(negedge clk);
            `CHECK(req_valid === 1'b1 && req_addr === line_base &&
                   req_len === BURST_LEN_W'(BEATS_PER_LINE - 1),
                   "Incorrect or unstable request for line %h", line_base)
        end

        req_ready = 1;
        @(posedge clk);
        `CHECK(req_valid && req_ready && req_addr === line_base &&
               req_len === BURST_LEN_W'(BEATS_PER_LINE - 1),
               "Incorrect request handshake for line %h", line_base)
        accepted_addr = req_addr;
        accepted_beats = int'(req_len) + 1;
        @(negedge clk);
        req_ready = 0;

        for (int beat = 0; beat < accepted_beats; beat++) begin
            if (beat == 2) begin
                if (redirect) begin
                    pc_if = line_base + B;
                    branch_cache_miss = 1;
                end
                // Insert a gap before the next beat.
                @(negedge clk);
            end

            beat_addr = accepted_addr + 8 * beat;
            resp_rdata = {memory_word(beat_addr + 4), memory_word(beat_addr)};
            resp_valid = 1;
            resp_last = (beat == accepted_beats - 1);
            do begin
                @(posedge clk);
            end while (resp_ready !== 1'b1);
            `CHECK(instr_hit_if === 1'b0 && req_valid === 1'b0,
                   "Lookup or a second request appeared before refill completion")
            @(negedge clk);
            resp_valid = 0;
            resp_last = 0;
        end

        if (redirect) begin
            `CHECK(instr_hit_if === 1'b0, "Refill leaked into the redirected set")
            pc_if = line_base;
            #1;
            branch_cache_miss = 0;
        end
    endtask

    task automatic read_line(input logic [31:0] line_base);
        for (int word_index = 0; word_index < WORDS_PER_LINE; word_index++) begin
            pc_if = line_base + 4 * word_index;
            #1;
            `CHECK(instr_hit_if === 1'b1 && instr_if === memory_word(pc_if) &&
                   req_valid === 1'b0,
                   "Readback failed at PC %h (instruction data %h)", pc_if, instr_if)
            @(negedge clk);
        end
    endtask

    initial begin
        #100000;
        $fatal(1, "I-cache integration test timed out");
    end

    initial begin
        dump_setup;
        @(negedge clk);
        reset = 0;

        for (int set_index = 0; set_index < S; set_index++) begin
            for (int way = 0; way < E; way++) begin
                refill_line(line_address(set_index, way), set_index == 0 && way == 0);
                read_line(line_address(set_index, way));
            end
        end

        for (int set_index = 0; set_index < S; set_index++) begin
            for (int way = 0; way < E; way++) begin
                read_line(line_address(set_index, way));
            end
        end

        if (error_cnt == 0) $display("TEST PASSED");
        else                $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end
endmodule
