`timescale 1ns / 1ps
//==============================================================//
//  Module:       main_mem
//  File:         main_mem.sv
//  Description:  Dual-port synchronous memory with byte write enables
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   MEM_SIZE     - memory capacity in bytes
//                DATA_W       - entry width in bits
//
//  Notes:        Optionally loads entry-width words from `MAIN_MEM_HEX.
//                Provides no collision detection or arbitration.
//
//  Constraints:
//    - DATA_W must be a positive multiple of 8.
//    - MEM_SIZE is intended to be a power of two.
//    - MEM_SIZE must be evenly divisible by bytes_per_entry.
//    - Memory depth (mem_depth) must be greater than one.
//    - Each enabled port's address must be less than mem_depth.
//    - Simultaneous accesses to the same entry involving a write
//      are unsupported.
//==============================================================//

module main_mem #(
    parameter int MEM_SIZE      = 131_072,
    parameter int DATA_W        = 64,
    localparam int ENTRY_ADDR_W = $clog2(MEM_SIZE/(DATA_W/8))
) (
    input  logic                    clk_i,
    input  logic                    reset_i,

    // port A interface
    input  logic                    en_a_i,
    input  logic [ENTRY_ADDR_W-1:0] addr_a_i,
    input  logic [(DATA_W/8)-1:0]   byte_we_a_i,
    input  logic [DATA_W-1:0]       wdata_a_i,
    output logic [DATA_W-1:0]       rdata_a_o,
    output logic                    rvalid_a_o,

    // port B interface
    input  logic                    en_b_i,
    input  logic [ENTRY_ADDR_W-1:0] addr_b_i,
    input  logic [(DATA_W/8)-1:0]   byte_we_b_i,
    input  logic [DATA_W-1:0]       wdata_b_i,
    output logic [DATA_W-1:0]       rdata_b_o,
    output logic                    rvalid_b_o
);

    localparam int bytes_per_entry = DATA_W/8;
    localparam int mem_depth = MEM_SIZE/bytes_per_entry;

    (* ram_style = "block" *)
    logic [DATA_W-1:0] mem_array [0:mem_depth-1];

`ifdef MAIN_MEM_HEX
    initial $readmemh(`MAIN_MEM_HEX, mem_array);
`endif

    // valid logic
    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            rvalid_a_o <= 1'b0;
            rvalid_b_o <= 1'b0;
        end else begin
            rvalid_a_o <= en_a_i && !byte_we_a_i;
            rvalid_b_o <= en_b_i && !byte_we_b_i;
        end
    end

    // Port A Write logic
    always @(posedge clk_i) begin
        if (en_a_i) begin
            for (int i = 0; i < bytes_per_entry; i++) begin
                if (byte_we_a_i[i]) begin
                    mem_array[addr_a_i][i*8 +: 8] <= wdata_a_i[i*8 +: 8];
                end
            end
        end
    end

    // Port A Read logic
    always @(posedge clk_i) begin
        if (en_a_i) begin
            if (!byte_we_a_i) begin
                rdata_a_o <= mem_array[addr_a_i];
            end
        end
    end

    // Port B Write logic
    always @(posedge clk_i) begin
        if (en_b_i) begin
            for (int i = 0; i < bytes_per_entry; i++) begin
                if (byte_we_b_i[i]) begin
                    mem_array[addr_b_i][i*8 +: 8] <= wdata_b_i[i*8 +: 8];
                end
            end
        end
    end

    // Port B Read logic
    always @(posedge clk_i) begin
        if (en_b_i) begin
            if (!byte_we_b_i) begin
                rdata_b_o <= mem_array[addr_b_i];
            end
        end
    end

endmodule
