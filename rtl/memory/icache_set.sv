`timescale 1ns / 1ps
//==============================================================//
//  Module:       icache_set
//  File:         icache_set.sv
//  Description:  Stores instruction cache lines and tags for one
//                set and selects the refill victim using LRU
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   B            - bytes per line
//                E            - ways per set
//                num_tag_bits - cache tag width in bits
//                REP_DATA_W   - refill data width in bits
//                READ_DATA_W  - lookup data width in bits
//
//  Notes:        Refill start selects and invalidates the victim.
//                The final write commits the tag and marks it valid.
//==============================================================//

module icache_set #(
    parameter int B             = 64,
    parameter int E             = 4,
    parameter int num_tag_bits  = 21,
    parameter int REP_DATA_W    = 64,
    parameter int READ_DATA_W   = 32,
    localparam int bytes_per_beat = REP_DATA_W / 8,
    localparam int beats_per_line = B / bytes_per_beat,
    localparam int beat_index_bits = (beats_per_line > 1) ? $clog2(beats_per_line) : 1
) (
    // Clock & reset_i
    input  logic                               clk_i,
    input  logic                               reset_i,

    // Control inputs
    input logic                                lookup_active_i,
    input logic                                replacement_active_i,

    // Address & data inputs
    input  logic [$clog2(B)-1:0]               block_i,
    input  logic [num_tag_bits-1:0]            tag_i,
    input  logic [REP_DATA_W-1:0]              rep_word_i,

    // data outputs
    output logic [READ_DATA_W-1:0]             data_o,
    output logic                               cache_set_miss_o,

    // Refill Interface
    input logic                                refill_start_i,
    input logic [num_tag_bits-1:0]             refill_tag_i,
    input logic [beat_index_bits-1:0]          refill_beat_i,
    input logic                                refill_we_i,
    input logic                                refill_complete_i
);

    // ----- Parameters -----
    localparam int words_per_beat = REP_DATA_W/READ_DATA_W;
    localparam int word_select_bits = (words_per_beat > 1) ? $clog2(words_per_beat) : 1;

    // ----- tag_i + validity -----
    logic [num_tag_bits-1:0] way_tags [E-1:0];
    logic [E-1:0]            valid_bits;
    logic [E-1:0]            matched_way;

    // ----- Replacement policy -----
    logic [$clog2(E)-1:0]       lru_bits [E-1:0];
    logic [$clog2(E)-1:0]       last_lru_status;
    logic [$clog2(E)-1:0]       next_fill_way;
    logic [$clog2(E)-1:0]       victim_way;

    // ----- data storage -----
    (* ram_style = "distributed" *)
    logic [REP_DATA_W-1:0] set_data [(E * beats_per_line)-1:0];

    // ----- block_i addressing -----
    logic [word_select_bits-1:0] word_offset;
    logic [beat_index_bits-1:0]  beat_index;
    logic [$clog2(E)-1:0]        lookup_way;

    //tag_i and valid comparison logic
    always_comb begin

        matched_way = 0;
        cache_set_miss_o = 1;
        last_lru_status = 0;

        if (lookup_active_i) begin
             //Determine if a block matches
            for (int i = 0; i < E; i = i + 1) begin
                if (valid_bits[i] == 1 && tag_i == way_tags[i]) begin
                    matched_way[i] = 1;
                    last_lru_status = lru_bits[i];
                end else begin
                    matched_way[i] = 0;
                end
            end

            //Declare a miss
            if (matched_way == 0) cache_set_miss_o = 1;
            else                    cache_set_miss_o = 0;

        end
    end

    always_ff @(posedge clk_i) begin : metadata_update
        if (reset_i) begin
            valid_bits  <= 0;
            next_fill_way   <= 0;
            victim_way <= 0;

            for (int i = 0; i < E; i = i + 1) begin
                lru_bits[i] <= 0;
            end
        end else begin
            if (lookup_active_i && ~cache_set_miss_o) begin
                for (int i = 0; i < E; i = i + 1) begin
                    if (~matched_way[i] && valid_bits[i] && lru_bits[i] < last_lru_status) begin
                        lru_bits[i] <= lru_bits[i] + 1;
                    end else if (matched_way[i]) begin
                        lru_bits[i] <= 0;
                    end
                end
            end else if (replacement_active_i) begin
                if (refill_start_i) begin
                    if (valid_bits == '1) begin
                       for (int i = 0; i < E; i = i + 1) begin
                            if (lru_bits[i] == E-1) lru_bits[i] <= 0;
                            else                    lru_bits[i] <= lru_bits[i] + 1;
                        end
                    end else begin
                        next_fill_way <= next_fill_way + 1;

                        for (int i = 0; i < E; i = i + 1) begin
                            if      (i == next_fill_way) lru_bits[i] <= 0;
                            else if (i < next_fill_way)  lru_bits[i] <= lru_bits[i] + 1;
                        end
                    end

                    // Removal block selection
                    if (valid_bits == '1) begin
                        for (int i = 0; i < E; i = i + 1) begin
                            if (lru_bits[i] == E-1) begin
                                victim_way    <= i;
                                valid_bits[i] <= 1'b0;
                            end
                        end
                    end else begin
                        victim_way                <= next_fill_way;
                        valid_bits[next_fill_way] <= 1'b0;
                    end
                end

                if (refill_complete_i) begin
                    for (int i = 0; i < E; i = i + 1) begin
                        if (i == victim_way) valid_bits[i] <= 1'b1;
                    end
                end
            end
        end
    end : metadata_update

    always @(posedge clk_i) begin : data_update
        if (replacement_active_i && refill_we_i) begin
            set_data[(victim_way*beats_per_line) + refill_beat_i] <= rep_word_i;

            if (refill_complete_i) way_tags[victim_way]     <= refill_tag_i;
        end
    end : data_update

    //Output logic
    always_comb begin
        lookup_way = 0;

        if (matched_way != 0) begin
            for (int i = 0; i < E; i = i + 1) begin
                if (matched_way[i]) lookup_way = i;
            end
        end

        beat_index = beat_index_bits'(block_i >> $clog2(bytes_per_beat));
        word_offset = (words_per_beat > 1)
                    ? word_select_bits'(block_i >> $clog2(READ_DATA_W/8)) : '0;
        data_o = set_data[(lookup_way*beats_per_line) + beat_index]
                         [(word_offset * READ_DATA_W) +: READ_DATA_W];
    end

endmodule
