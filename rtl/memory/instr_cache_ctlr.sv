`timescale 1ns / 1ps
//==============================================================//
//  Module:       instr_cache_ctlr
//  File:         instr_cache_ctlr.sv
//  Description:  Decodes the fetch set and sequences ready/valid
//                cache line refills
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   S            - number of sets
//                B            - bytes per line
//                num_tag_bits - cache tag width in bits
//                REP_DATA_W   - refill data width in bits
//                BURST_LEN_W  - request length field width in bits
//                ADDR_W       - byte address width in bits
//
//  Notes:        One refill can be outstanding. The saved request
//                address selects the refill set and tag.
//                Response error handling is unsupported.
//==============================================================//
`include "control_macros.sv"

module instr_cache_ctlr #(
    parameter int S = 32,
    parameter int B = 64,
    parameter int num_tag_bits = 21,
    parameter int REP_DATA_W = 64,
    parameter int BURST_LEN_W = 4,
    parameter int ADDR_W = 32
) (
    // Clock & reset_i
    input  logic                                clk_i,
    input  logic                                reset_i,

    // Control inputs
    input  logic [ADDR_W-1:0]                   pc_if_i,
    input  logic [S-1:0]                        miss_array_i,
    input  logic                                branch_cache_miss_i,
    input  logic [1:0]                          branch_op_ex_i,

    // Control outputs
    output logic [$clog2(S)-1:0]                lookup_set_o,
    output logic [S-1:0]                        lookup_array_o,
    output logic [S-1:0]                        replacement_array_o,
    output logic                                instr_hit_if_o,
    output logic                                ic_repl_permit_o,

    // Request Interface
    output logic                                req_valid_o,
    input  logic                                req_ready_i,
    output logic [ADDR_W-1:0]                   req_addr_o,
    output logic [BURST_LEN_W-1:0]              req_len_o,

    // Response Interface
    input  logic                                resp_valid_i,
    output logic                                resp_ready_o,
    input  logic                                resp_last_i ,
    input  logic                                resp_error_i,

    // Refill Interface
    output logic                                refill_start_o,
    output logic [num_tag_bits-1:0]             refill_tag_o,
    output logic [$clog2(B/(REP_DATA_W/8))-1:0] refill_beat_o,
    output logic                                refill_we_o,
    output logic                                refill_complete_o
);

    localparam int b = $clog2(B);
    localparam int s = $clog2(S);

    localparam int bytes_per_beat = REP_DATA_W/8;
    localparam int beats_per_line = B/bytes_per_beat;
    localparam int beat_index_bits = $clog2(beats_per_line);

    // ----- state machine state type -----
    typedef enum logic [1:0] {
    MONITOR = 2'b00,
    REQUEST = 2'b01,
    REFILL  = 2'b10
    } replacement_state_t;

    replacement_state_t rep_present_st;
    replacement_state_t rep_nxt_st;

    logic [beat_index_bits-1:0] refill_beat_nxt;

    logic [ADDR_W-1:0]      req_addr_nxt;
    logic [s-1:0]           refill_set;

    // ----- Delay FSM states -----
    typedef enum logic [0:0] {
        READY_TO_DELAY = 1'b0,
        DELAY_COMPLETE = 1'b1
    } delay_state_t;

    // ----- State registers -----
    delay_state_t dly_present_st;
    delay_state_t dly_nxt_st;

    // State update logic
    always_ff @(posedge clk_i) begin
        if (reset_i) dly_present_st <= READY_TO_DELAY;
        else         dly_present_st <= dly_nxt_st;
    end

    // Next state logic
    always_comb begin
        dly_nxt_st = dly_present_st;

        case (dly_present_st)
            READY_TO_DELAY: if (~ic_repl_permit_o & ~instr_hit_if_o)  dly_nxt_st = DELAY_COMPLETE;
            DELAY_COMPLETE: if (instr_hit_if_o | branch_cache_miss_i) dly_nxt_st = READY_TO_DELAY;
            default: dly_nxt_st = READY_TO_DELAY;
        endcase
    end


    // Decode input sets
    assign lookup_set_o        = pc_if_i[s+b-1:b];
    assign refill_set          = req_addr_o[s+b-1:b];
    assign lookup_array_o      = (rep_present_st == MONITOR) ? 1'b1 << lookup_set_o : 0;
    assign replacement_array_o = (rep_present_st != MONITOR) ? 1'b1 << refill_set : 0;
    assign instr_hit_if_o      = (rep_present_st == MONITOR) ? ~miss_array_i[lookup_set_o] : 1'b0;

    // Recovery blocks replacement even after the branch delay has completed.
    assign ic_repl_permit_o = reset_i ? 1'b0 : ((branch_op_ex_i == `NON_BRANCH) |
                                                (dly_present_st == DELAY_COMPLETE))
                                                & ~branch_cache_miss_i;

    always_ff @(posedge clk_i) begin : rep_fsm_seq
        if (reset_i) begin
            rep_present_st <= MONITOR;
            refill_beat_o  <= '0;

            req_addr_o     <= 0;
        end else begin
            rep_present_st <= rep_nxt_st;
            refill_beat_o  <= refill_beat_nxt;

            req_addr_o     <= req_addr_nxt;
        end
    end

    always_comb begin : rep_fsm_comb
        // Initialization
        req_addr_nxt = req_addr_o;

        refill_start_o    = 1'b0;
        refill_we_o       = 1'b0;
        refill_complete_o = 1'b0;

        refill_tag_o  = req_addr_o[ADDR_W-1:s+b];

        rep_nxt_st      = rep_present_st;
        refill_beat_nxt = refill_beat_o;

        case (rep_present_st)
            MONITOR: begin
                req_valid_o  = 1'b0;
                resp_ready_o = 1'b0;

                if (~instr_hit_if_o && ic_repl_permit_o) begin
                    req_addr_nxt = {pc_if_i[ADDR_W-1:b], {b{1'b0}}};

                    rep_nxt_st    = REQUEST;
                end
            end

            REQUEST: begin
                req_valid_o  = 1'b1;
                resp_ready_o = 1'b0;

                if (req_valid_o && req_ready_i) begin
                    refill_start_o  = 1'b1;

                    refill_beat_nxt = '0;
                    rep_nxt_st      = REFILL;
                end
            end

            REFILL: begin
                req_valid_o  = 1'b0;
                resp_ready_o = 1'b1;

                if (resp_valid_i && resp_ready_o) begin
                    refill_we_o  = 1'b1;

                    if (refill_beat_o == req_len_o && resp_last_i) begin
                        refill_beat_nxt = '0;
                        refill_complete_o = 1'b1;

                        rep_nxt_st = MONITOR;
                    end else begin
                        refill_beat_nxt = refill_beat_o + 1'b1;
                    end
                end
            end

            default: begin
                req_valid_o  = 1'b0;
                resp_ready_o = 1'b0;
                rep_nxt_st   = MONITOR;
            end

        endcase
    end

    assign req_len_o = BURST_LEN_W'(beats_per_line - 1);

endmodule
