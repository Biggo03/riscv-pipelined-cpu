`timescale 1ns / 1ps
//==============================================================//
//  Module:       main_mem_port_ctlr
//  File:         main_mem_port_ctlr.sv
//  Description:  Bridges ready/valid requests to one synchronous
//                main_mem port. Supports one outstanding transaction,
//                incrementing read bursts, and single-beat byte writes.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   MEM_SIZE    - memory capacity in bytes
//                DATA_W      - entry width in bits
//                BURST_LEN_W - width of the beats-minus-one field
//                ADDR_W      - request byte address width
//
//  Notes:        Drops the byte offset from the request address, adds
//                the burst beat index, and truncates to ENTRY_ADDR_W.
//                Performs no alignment or bounds checks. Out-of-range
//                addresses can alias or select invalid entries.
//                resp_error_o is tied low.
//
//  Constraints:
//    - DATA_W / 8 must be a positive power of two and DATA_W must
//      be a multiple of 8.
//    - MEM_SIZE and DATA_W must match main_mem. MEM_SIZE must be
//      divisible by the entry size and provide at least two entries.
//    - Request byte addresses must be aligned to the entry size and
//      relative to the start of memory. All beats must fit in memory.
//==============================================================//

module main_mem_port_ctlr #(
    parameter int MEM_SIZE = 131_072,
    parameter int DATA_W = 64,
    parameter int BURST_LEN_W = 4,
    parameter int ADDR_W = 32,
    localparam int ENTRY_ADDR_W = $clog2(MEM_SIZE/(DATA_W/8))
) (
    input logic clk_i,
    input logic reset_i,

    // Request Interface
    input  logic                    req_valid_i,
    output logic                    req_ready_o,
    input  logic [ADDR_W-1:0]       req_addr_i,
    input  logic                    req_write_i,
    input  logic [DATA_W-1:0]       req_wdata_i,
    input  logic [(DATA_W/8)-1:0]   req_byte_en_i,
    input  logic [BURST_LEN_W-1:0]  req_len_i,

    // Response Interface
    output logic                    resp_valid_o,
    input  logic                    resp_ready_i,
    output logic                    resp_last_o,
    output logic                    resp_error_o,
    output logic [DATA_W-1:0]       resp_rdata_o,

    // Memory Interface
    output logic                    mem_en_o,
    output logic [ENTRY_ADDR_W-1:0] mem_entry_addr_o,
    output logic [(DATA_W/8)-1:0]   mem_byte_we_o,
    output logic [DATA_W-1:0]       mem_wdata_o,
    input  logic [DATA_W-1:0]       mem_rdata_i,
    input  logic                    mem_rvalid_i
);

    localparam entry_offset = $clog2(DATA_W/8);

    typedef enum logic [1:0] {
        IDLE       = 2'b00,
        READ       = 2'b01,
        WRITE      = 2'b10,
        WRITE_HOLD = 2'b11
    } mem_ctlr_st_t;

    mem_ctlr_st_t mem_ctlr_present_st;
    mem_ctlr_st_t mem_ctlr_nxt_st;

    logic [BURST_LEN_W-1:0] beat_cntr_r;
    logic [BURST_LEN_W-1:0] beat_cntr_nxt;

    logic [BURST_LEN_W-1:0] req_len_r;
    logic [BURST_LEN_W-1:0] req_len_nxt;

    logic [ADDR_W-1:0] req_addr_r;
    logic [ADDR_W-1:0] req_addr_nxt;

    logic [DATA_W-1:0] req_wdata_r;
    logic [DATA_W-1:0] req_wdata_nxt;

    logic [(DATA_W/8)-1:0] req_byte_en_r;
    logic [(DATA_W/8)-1:0] req_byte_en_nxt;

    logic pending_valid_r;
    logic pending_valid_nxt;

    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            mem_ctlr_present_st <= IDLE;

            req_addr_r <= 0;

            // Read
            beat_cntr_r     <= 0;
            req_len_r       <= 0;
            pending_valid_r <= 1'b0;

            // Write
            req_wdata_r   <= 0;
            req_byte_en_r <= '0;
        end else begin
            mem_ctlr_present_st <= mem_ctlr_nxt_st;

            req_addr_r <= req_addr_nxt;

            // Read
            beat_cntr_r     <= beat_cntr_nxt;
            req_len_r       <= req_len_nxt;
            pending_valid_r <= pending_valid_nxt;

            // Write
            req_wdata_r   <= req_wdata_nxt;
            req_byte_en_r <= req_byte_en_nxt;
        end
    end

    // Don't allow valid response on reset
    assign resp_valid_o = !reset_i &&
                          (((mem_ctlr_present_st == READ) && (pending_valid_r || mem_rvalid_i)) ||
                          ((mem_ctlr_present_st == WRITE) || (mem_ctlr_present_st == WRITE_HOLD)));

    always_comb begin
        mem_ctlr_nxt_st = mem_ctlr_present_st;

        req_len_nxt     = req_len_r;
        req_addr_nxt    = req_addr_r;
        req_wdata_nxt   = req_wdata_r;
        req_byte_en_nxt = req_byte_en_r;

        resp_last_o  = 1'b0;
        resp_error_o = 1'b0; // error un-implemented

        mem_en_o      = 1'b0;
        mem_byte_we_o = '0;
        mem_wdata_o   = 0;

        beat_cntr_nxt = beat_cntr_r;
        pending_valid_nxt = 1'b0;

        case (mem_ctlr_present_st)
            IDLE: begin
                req_ready_o = 1'b1;

                if (req_valid_i) begin
                    if (req_write_i) mem_ctlr_nxt_st = WRITE;
                    else             mem_ctlr_nxt_st = READ;

                    req_addr_nxt  = req_addr_i;

                    // Read signals
                    beat_cntr_nxt = 0;
                    req_len_nxt   = req_len_i;

                    // Write signals
                    req_wdata_nxt   = req_wdata_i;
                    req_byte_en_nxt = req_byte_en_i;
                end
            end

            READ: begin
                req_ready_o = 1'b0;
                resp_last_o = (beat_cntr_r == req_len_r);

                if (resp_valid_o) begin
                    if (resp_ready_i) begin
                        if (resp_last_o) begin
                            mem_ctlr_nxt_st = IDLE;

                            mem_en_o = 1'b0;
                            pending_valid_nxt = 1'b0;
                            beat_cntr_nxt = 0;
                        end else begin
                            mem_en_o          = 1'b1;
                            pending_valid_nxt = 1'b0;
                            beat_cntr_nxt = beat_cntr_r + 1;
                        end
                    end else begin
                        mem_en_o          = 1'b0;
                        pending_valid_nxt = 1'b1;
                    end
                end else begin
                    mem_en_o          = 1'b1;
                    pending_valid_nxt = 1'b0;
                end
            end

            WRITE: begin
                req_ready_o = 1'b0;
                resp_last_o = 1'b1;

                mem_wdata_o   = req_wdata_r;
                mem_byte_we_o = req_byte_en_r;
                mem_en_o      = |req_byte_en_r;

                // No latency handshake, allow holding
                if (resp_ready_i) mem_ctlr_nxt_st = IDLE;
                else              mem_ctlr_nxt_st = WRITE_HOLD;
            end

            WRITE_HOLD: begin
                req_ready_o = 1'b0;
                resp_last_o = 1'b1;

                if (resp_ready_i) begin
                    mem_ctlr_nxt_st = IDLE;
                end

            end

            default: begin
                req_ready_o = 1'b0;
                mem_ctlr_nxt_st = IDLE;
            end
        endcase

        // Ensure no transaction on reset
        if (reset_i) begin
            mem_en_o = 1'b0;
            req_ready_o = 1'b0;
        end
    end

    assign resp_rdata_o = mem_rdata_i;
    assign mem_entry_addr_o = ENTRY_ADDR_W'((req_addr_r >> entry_offset) + beat_cntr_nxt);

endmodule
