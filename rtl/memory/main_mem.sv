`timescale 1ns / 1ps
//==============================================================//
//  Module:       main_mem
//  File:         main_mem.sv
//  Description:  Wraps main_mem_bram and registers read-valid for each port.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   MEM_SIZE     - memory capacity in bytes
//                DATA_W       - entry width in bits
//
//  Notes:        Read-valid aligns with the synchronous BRAM read data.
//                reset_i synchronously clears both read-valid outputs.
//                The caller must deassert both port enables during reset.
//                Memory geometry and access constraints are in main_mem_bram.sv.
//==============================================================//

module main_mem #(
    parameter int MEM_SIZE      = 131_072,
    parameter int DATA_W        = 64,
    localparam int ENTRY_ADDR_W = $clog2(MEM_SIZE/(DATA_W/8))
) (
    input  logic                    clk_i,
    input  logic                    reset_i,

    // Port A interface
    input  logic                    en_a_i,
    input  logic [ENTRY_ADDR_W-1:0] addr_a_i,
    input  logic [(DATA_W/8)-1:0]   byte_we_a_i,
    input  logic [DATA_W-1:0]       wdata_a_i,
    output logic [DATA_W-1:0]       rdata_a_o,
    output logic                    rvalid_a_o,

    // Port B interface
    input  logic                    en_b_i,
    input  logic [ENTRY_ADDR_W-1:0] addr_b_i,
    input  logic [(DATA_W/8)-1:0]   byte_we_b_i,
    input  logic [DATA_W-1:0]       wdata_b_i,
    output logic [DATA_W-1:0]       rdata_b_o,
    output logic                    rvalid_b_o
);

    // Read-valid logic
    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            rvalid_a_o <= 1'b0;
            rvalid_b_o <= 1'b0;
        end else begin
            rvalid_a_o <= en_a_i && (~|byte_we_a_i);
            rvalid_b_o <= en_b_i && (~|byte_we_b_i);
        end
    end

    // BRAM instantiation
    main_mem_bram #(
        .MEM_SIZE                       (MEM_SIZE),
        .DATA_W                         (DATA_W)
    ) u_main_mem_bram (
        // Clock & reset
        .clk_i                          (clk_i),

        // Port A
        .en_a_i                         (en_a_i),
        .addr_a_i                       (addr_a_i),
        .byte_we_a_i                    (byte_we_a_i),
        .wdata_a_i                      (wdata_a_i),
        .rdata_a_o                      (rdata_a_o),

        // port B
        .en_b_i                         (en_b_i),
        .addr_b_i                       (addr_b_i),
        .byte_we_b_i                    (byte_we_b_i),
        .wdata_b_i                      (wdata_b_i),
        .rdata_b_o                      (rdata_b_o)
    );
endmodule
