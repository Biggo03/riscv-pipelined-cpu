`default_nettype none

//==============================================================//
//  Module:       main_mem_model
//  File:         main_mem_model.sv
//  Description:  Fixed-geometry instruction memory model for
//                I-cache sanity tests in simulation.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        Loads a 16 KiB image from `INSTR_HEX_FILE`.
//                Matches the default I-cache geometry of
//                64-byte lines and 64-bit response beats.
//==============================================================//
module main_mem_model (

    input  logic         clk_i,
    input  logic         reset_i,

    // Request Interface
    input logic                          req_valid_i,
    output  logic                        req_ready_o,
    input logic [31:0]                   req_addr_i,
    input logic [3:0]                    req_len_i,

    // Response Interface
    output logic                         resp_valid_o,
    input  logic                         resp_ready_i,
    output logic                         resp_last_o,
    output logic                         resp_error_o,
    output logic [63:0]                  resp_rdata_o
);

    typedef enum logic {
        IDLE  = 1'b0,
        REQ   = 1'b1
    } main_mem_state_t;

    main_mem_state_t mem_present_st;
    main_mem_state_t mem_nxt_st;

    logic [31:0] beat_cntr_r;
    logic [31:0] beat_cntr_nxt;

    logic [31:0] mem_array [4095:0];
    logic [31:0] resp_word_index;

    // Req/resp intermediate
    logic [3:0] req_len_nxt;
    logic [3:0] req_len_r;

    logic [31:0] req_addr_nxt;
    logic [31:0] req_addr_r;

    initial begin
        $readmemh(`INSTR_HEX_FILE, mem_array);
    end

    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            mem_present_st <= IDLE;
            beat_cntr_r    <= 0;
            req_addr_r     <= 0;
        end else begin
            mem_present_st <= mem_nxt_st;
            beat_cntr_r    <= beat_cntr_nxt;
            req_addr_r     <= req_addr_nxt;

            req_len_r      <= req_len_nxt;
        end
    end

    always_comb begin
        mem_nxt_st = mem_present_st;

        req_len_nxt  = req_len_r;
        req_addr_nxt = req_addr_r;

        resp_last_o  = 1'b0;
        resp_error_o = 1'b0; // error un-implemented

        beat_cntr_nxt = beat_cntr_r;

        case (mem_present_st)
            IDLE: begin
                req_ready_o  = 1'b1;
                resp_valid_o = 1'b0;

                if (req_valid_i) begin
                    mem_nxt_st = REQ;
                    beat_cntr_nxt = 0;

                    req_len_nxt  = req_len_i;
                    req_addr_nxt = req_addr_i;
                end
            end

            REQ: begin
                req_ready_o  = 1'b0;
                resp_valid_o = 1'b1;

                if (resp_ready_i) begin

                    if (beat_cntr_r == req_len_r) begin
                        mem_nxt_st = IDLE;
                        beat_cntr_nxt = 0;

                    end else begin
                        beat_cntr_nxt = beat_cntr_r + 1;
                    end
                end

                if (beat_cntr_r == req_len_r) resp_last_o = 1'b1;
                else                          resp_last_o = 1'b0;
            end

            default: begin
                req_ready_o  = 1'b0;
                resp_valid_o = 1'b0;
                mem_nxt_st   = IDLE;
            end
        endcase
    end

    // Each line holds 16 words, and each response beat returns two words.
    assign resp_word_index = (req_addr_r[31:6] * 16) + (beat_cntr_r * 2);
    assign resp_rdata_o = {mem_array[resp_word_index + 1], mem_array[resp_word_index]};

endmodule
