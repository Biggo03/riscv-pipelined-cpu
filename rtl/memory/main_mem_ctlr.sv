`timescale 1ns / 1ps
//==============================================================//
//  Module:       main_mem_ctlr
//  File:         main_mem_ctlr.sv
//  Description:  Connects one ready/valid requester to a main_mem port
//                through main_mem_port_ctlr.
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
//  Notes:        Inherits the address and transaction constraints of
//                main_mem_port_ctlr.
//==============================================================//

module main_mem_ctlr #(
    parameter int MEM_SIZE = 131_072,
    parameter int DATA_W = 64,
    parameter int BURST_LEN_W = 4,
    parameter int ADDR_W = 32,
    localparam int ENTRY_ADDR_W = $clog2(MEM_SIZE/(DATA_W/8))
) (
    input  logic                    clk_i,
    input  logic                    reset_i,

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

    main_mem_port_ctlr #(
        .MEM_SIZE                       (MEM_SIZE),
        .DATA_W                         (DATA_W),
        .BURST_LEN_W                    (BURST_LEN_W),
        .ADDR_W                         (ADDR_W)
    ) u_main_mem_port_ctlr (
        // Clock & reset
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Request interface
        .req_valid_i                    (req_valid_i),
        .req_ready_o                    (req_ready_o),
        .req_addr_i                     (req_addr_i),
        .req_write_i                    (req_write_i),
        .req_wdata_i                    (req_wdata_i),
        .req_byte_en_i                  (req_byte_en_i),
        .req_len_i                      (req_len_i),

        // Response interface
        .resp_valid_o                   (resp_valid_o),
        .resp_ready_i                   (resp_ready_i),
        .resp_last_o                    (resp_last_o),
        .resp_error_o                   (resp_error_o),
        .resp_rdata_o                   (resp_rdata_o),

        // Memory interface
        .mem_en_o                       (mem_en_o),
        .mem_entry_addr_o               (mem_entry_addr_o),
        .mem_byte_we_o                  (mem_byte_we_o),
        .mem_wdata_o                    (mem_wdata_o),
        .mem_rdata_i                    (mem_rdata_i),
        .mem_rvalid_i                   (mem_rvalid_i)
    );
endmodule
