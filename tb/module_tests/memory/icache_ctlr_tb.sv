`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "tb_macros.sv"
`include "control_macros.sv"

//==============================================================//
//  Module:       icache_ctlr_tb
//  File:         icache_ctlr_tb.sv
//  Description:  Testbench for the icache_ctlr module.
//
//                 This testbench verifies:
//                   - Active-set decode from the selected set index
//                   - Instruction hit indication from miss-array inputs
//                   - FSM behavior for branch hit, miss, and misprediction cases
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   None.
//
//  Notes:        Checks refill sequencing through the controller ports.
//==============================================================//
module icache_ctlr_tb;
    localparam int S = 64;
    localparam int SET_WIDTH = $clog2(S);
    localparam int TAG_WIDTH = 32 - SET_WIDTH - 6;
    localparam logic [31:0] MISS_PC = 32'h12345FE4;
    localparam logic [31:0] LINE_ADDR = 32'h12345FC0;
    localparam logic [SET_WIDTH-1:0] REFILL_SET = LINE_ADDR[6 +: SET_WIDTH];

    logic clk = 0;
    logic reset = 1;
    logic [31:0] pc_if = 0;
    logic [SET_WIDTH-1:0] lookup_set;
    logic [S-1:0] miss_array = 0;
    logic [S-1:0] lookup_array, replacement_array;
    logic branch_cache_miss = 0;
    logic [1:0] branch_op_ex = `NON_BRANCH;
    logic lookup_hit, refill_permit;
    logic req_valid, req_ready = 0;
    logic [31:0] req_addr;
    logic [3:0] req_len;
    logic resp_valid = 0, resp_last = 0, resp_ready;
    logic refill_start, refill_we, refill_complete;
    logic [TAG_WIDTH-1:0] refill_tag;
    logic [2:0] refill_beat;
    int error_cnt = 0;

    fetch_unit u_fetch_unit (
        .clk_i                 (clk),
        .reset_i               (reset),
        .branch_cache_miss_i   (branch_cache_miss),
        .branch_op_ex_i        (branch_op_ex),
        .instr_lookup_hit_i    (lookup_hit),
        .instr_refill_permit_o (refill_permit)
    );

    icache_ctlr #(
        .S                     (S),
        .num_tag_bits          (TAG_WIDTH)
    ) u_DUT (
        .clk_i                 (clk),
        .reset_i               (reset),
        .lookup_set_o          (lookup_set),
        .pc_if_i               (pc_if),
        .miss_array_i          (miss_array),
        .lookup_array_o        (lookup_array),
        .replacement_array_o   (replacement_array),
        .lookup_hit_o          (lookup_hit),
        .refill_permit_i       (refill_permit),
        .req_valid_o           (req_valid),
        .req_ready_i           (req_ready),
        .req_addr_o            (req_addr),
        .req_len_o             (req_len),
        .resp_valid_i          (resp_valid),
        .resp_ready_o          (resp_ready),
        .resp_last_i           (resp_last),
        .resp_error_i          (1'b0),
        .refill_start_o        (refill_start),
        .refill_tag_o          (refill_tag),
        .refill_beat_o         (refill_beat),
        .refill_we_o           (refill_we),
        .refill_complete_o    (refill_complete)
    );

    always #5 clk = ~clk;

    task automatic check_refill_destination;
        `CHECK(refill_tag === LINE_ADDR[31 -: TAG_WIDTH] &&
               replacement_array === (S'(1) << REFILL_SET),
               "Refill destination changed")
    endtask

    initial begin
        dump_setup;
        @(negedge clk);
        miss_array = 64'h0123456789ABCDEF;

        // Check lookup of every set, including the highest bit.
        for (int i = 0; i < S; i++) begin
            pc_if = i << 6;
            #1;
            `CHECK(lookup_set === SET_WIDTH'(i) && lookup_array === (S'(1) << i) &&
                   lookup_hit === ~miss_array[i] && !refill_permit && !req_valid,
                   "Incorrect lookup or reset behavior for set %0d", i)
        end

        @(negedge clk);
        reset = 0;
        pc_if = MISS_PC;
        miss_array = 0;
        #1;
        `CHECK(lookup_hit && refill_permit && !req_valid, "Non-branch hit should remain in lookup")

        branch_op_ex = `BRANCH;
        @(negedge clk);
        `CHECK(lookup_hit && !refill_permit && !req_valid, "Branch hit should remain in lookup")

        // The branch delay and recovery pulse both defer the initial request.
        miss_array[REFILL_SET] = 1;
        #1;
        `CHECK(!refill_permit && !req_valid, "Branch miss must initially delay replacement")
        @(negedge clk);
        `CHECK(refill_permit && !req_valid, "Branch delay did not finish")
        branch_cache_miss = 1;
        #1;
        `CHECK(!refill_permit, "Recovery must block replacement")
        @(negedge clk);
        `CHECK(!req_valid, "Request started during recovery")

        branch_cache_miss = 0;
        #1;
        `CHECK(!refill_permit, "Recovery must rearm the delay")
        @(negedge clk);
        `CHECK(refill_permit && !req_valid, "Request must wait for the rearmed delay")
        @(negedge clk);

        // Hold the request across backpressure, even if the fetch PC changes.
        repeat (3) begin
            `CHECK(req_valid && req_addr === LINE_ADDR && req_len === 4'd7 &&
                   !refill_start && !resp_ready && lookup_array === '0,
                   "Request changed or advanced while blocked")
            check_refill_destination();
            pc_if = 32'h20;
            @(negedge clk);
        end
        req_ready = 1;
        #1;
        `CHECK(req_valid && refill_start, "Missing refill start")
        @(negedge clk);
        req_ready = 0;
        branch_cache_miss = 1;
        #1;
        `CHECK(!req_valid && resp_ready && !refill_permit,
               "Redirect interrupted the accepted request")

        for (int beat = 0; beat < 8; beat++) begin
            `CHECK(!refill_we && !refill_complete && refill_beat === 3'(beat),
                   "Refill progressed during a response gap")
            @(negedge clk);
            resp_valid = 1;
            resp_last = (beat == 7);
            #1;
            check_refill_destination();
            `CHECK(resp_ready && refill_we && refill_beat === 3'(beat) &&
                   refill_complete === resp_last,
                   "Incorrect refill controls for beat %0d", beat)
            @(negedge clk);
            resp_valid = 0;
            resp_last = 0;
            #1;
        end

        `CHECK(!resp_ready && replacement_array === '0 &&
               lookup_array === (S'(1) << lookup_set) && lookup_hit,
               "Final beat did not restore lookup at the redirected PC")
        if (error_cnt == 0) $display("TEST PASSED");
        else                $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end
endmodule
