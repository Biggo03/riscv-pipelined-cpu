`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "tb_macros.sv"

//==============================================================//
//  Module:       instr_cache_set_multi_tb
//  File:         instr_cache_set_multi_tb.sv
//  Description:  Testbench for the instr_cache_set_multi module.
//
//                 This testbench verifies:
//                   - Initial miss behavior and replacement startup
//                   - Replacement-data write-in and hit-path readback
//                   - LRU ordering updates after accesses and evictions
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   B, E - block size and associativity used by the test.
//
//  Notes:        Uses hierarchical access to verify the DUT LRU state directly.
//==============================================================//
module instr_cache_set_multi_tb;
    localparam int B = 64;
    localparam int E = 4;
    localparam int TAG_WIDTH = 26;
    localparam int BEATS = B / 8;
    localparam int WORDS = B / 4;

    logic clk = 0;
    logic reset = 1;
    logic lookup_active = 0, replacement_active = 0;
    logic [$clog2(B)-1:0] block = 0;
    logic [TAG_WIDTH-1:0] tag = 0, refill_tag = 0;
    logic [63:0] rep_word = 0;
    logic [31:0] data_out;
    logic cache_set_miss;
    logic refill_start = 0, refill_we = 0, refill_complete = 0;
    logic [$clog2(BEATS)-1:0] refill_beat = 0;
    int error_cnt = 0;

    instr_cache_set_multi #(
        .B                     (B),
        .E                     (E),
        .num_tag_bits          (TAG_WIDTH)
    ) u_DUT (
        .clk_i                 (clk),
        .reset_i               (reset),
        .lookup_active_i       (lookup_active),
        .replacement_active_i  (replacement_active),
        .block_i               (block),
        .tag_i                 (tag),
        .rep_word_i            (rep_word),
        .data_o                (data_out),
        .cache_set_miss_o      (cache_set_miss),
        .refill_start_i        (refill_start),
        .refill_tag_i          (refill_tag),
        .refill_beat_i         (refill_beat),
        .refill_we_i           (refill_we),
        .refill_complete_i     (refill_complete)
    );

    always #5 clk = ~clk;

    // Distinct data for each tag and word, including both halves of each beat.
    function automatic logic [31:0] expected_word(input logic [TAG_WIDTH-1:0] line_tag,
                                                  input int word_index);
        return (32'(line_tag) << 8) | 32'(word_index);
    endfunction

    task automatic check_miss(input logic [TAG_WIDTH-1:0] lookup_tag);
        lookup_active = 1;
        tag = lookup_tag;
        #1;
        `CHECK(cache_set_miss === 1'b1, "Unexpected hit for tag %h", lookup_tag)
        lookup_active = 0;
    endtask

    task automatic fill_line(input logic [TAG_WIDTH-1:0] line_tag,
                             input bit evicting,
                             input logic [TAG_WIDTH-1:0] evicted_tag);
        replacement_active = 1;
        refill_tag = line_tag;
        refill_start = 1;
        @(negedge clk);
        refill_start = 0;
        if (evicting)
            check_miss(evicted_tag);

        for (int beat = 0; beat < BEATS; beat++) begin
            refill_beat = $clog2(BEATS)'(beat);
            rep_word = {expected_word(line_tag, 2*beat + 1),
                        expected_word(line_tag, 2*beat)};
            refill_we = 1;
            refill_complete = (beat == BEATS-1);
            @(negedge clk);
            refill_we = 0;
            refill_complete = 0;
            if (beat < BEATS-1) begin
                check_miss(line_tag);
                if (beat == 2)
                    @(negedge clk);
            end
        end
        replacement_active = 0;
    endtask

    task automatic read_line(input logic [TAG_WIDTH-1:0] line_tag);
        lookup_active = 1;
        tag = line_tag;
        for (int word_index = 0; word_index < WORDS; word_index++) begin
            block = $clog2(B)'(word_index * 4);
            #1;
            `CHECK(cache_set_miss === 1'b0 && data_out === expected_word(line_tag, word_index),
                   "Incorrect read for tag %h word %0d", line_tag, word_index)
            @(negedge clk);
        end
        lookup_active = 0;
    endtask

    initial begin
        dump_setup;
        @(negedge clk);
        reset = 0;
        check_miss(26'd500);

        for (int way = 0; way < E; way++) begin
            fill_line(TAG_WIDTH'(500 + way), 0, '0);
            read_line(TAG_WIDTH'(500 + way));
        end

        // Touch way 0 last, making way 1 the least recently used.
        read_line(26'd500);
        fill_line(26'd1000, 1, 26'd501);
        check_miss(26'd501);
        read_line(26'd1000);
        read_line(26'd500);
        read_line(26'd502);
        read_line(26'd503);

        if (error_cnt == 0) $display("TEST PASSED");
        else                $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end
endmodule
