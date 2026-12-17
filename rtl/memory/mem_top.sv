`timescale 1ns / 1ps
//==============================================================//
//  Module:       mem_top
//  File:         mem_top.sv
//  Description:  Instruction-fetch and data memory for the core.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   MEM_DATA_W - instruction backing-memory entry width
//                MEM_SIZE   - instruction backing-memory capacity in bytes
//
//  Notes:        NO_ICACHE selects direct instruction memory.
//                Data memory is independent of instruction memory.
//==============================================================//

module mem_top #(
    parameter int MEM_DATA_W = 64,
    parameter int MEM_SIZE   = 131_072
) (
    // Clock & reset
    input  logic        clk_i,
    input  logic        reset_i,

    // Instruction fetch
    input  logic [31:0] pc_if_i,
    input  logic        branch_cache_miss_i,
    input  logic [1:0]  branch_op_ex_i,
    output logic [31:0] instr_if_o,
    output logic        instr_hit_if_o,

    // Data memory
    input  logic [31:0] alu_result_mem_i,
    input  logic [31:0] write_data_mem_i,
    input  logic [2:0]  width_src_mem_i,
    input  logic        mem_write_mem_i,
    output logic [31:0] read_data_mem_o
);

`ifndef NO_ICACHE
    localparam int CACHE_LINE_BYTES = 64;
    localparam int MIN_DATA_W = 32;
    localparam int MAX_DATA_W = CACHE_LINE_BYTES * 8;
    localparam bit DATA_W_SUPPORTED = (MEM_DATA_W >= MIN_DATA_W) &&
                                      (MEM_DATA_W <= MAX_DATA_W) &&
                                      ((MEM_DATA_W & (MEM_DATA_W - 1)) == 0);
    localparam int DATA_W = DATA_W_SUPPORTED ? MEM_DATA_W : MIN_DATA_W;
    localparam int BURST_LEN_W = $clog2(MAX_DATA_W / MIN_DATA_W);
    localparam int ENTRY_ADDR_W = $clog2(MEM_SIZE / (DATA_W / 8));

    if (!DATA_W_SUPPORTED) begin : g_invalid_mem_data_width
        $error("Unsupported MEM_DATA_W. Use 32, 64, 128, 256, or 512 bits");
    end

    // ----- Instruction memory request -----
    (* keep = "true" *) logic                   req_valid;
    (* keep = "true" *) logic                   req_ready;
    (* keep = "true" *) logic [31:0]            req_addr;
    (* keep = "true" *) logic [BURST_LEN_W-1:0] req_len;

    // ----- Instruction memory response -----
    (* keep = "true" *) logic                   resp_valid;
    (* keep = "true" *) logic                   resp_ready;
    (* keep = "true" *) logic [DATA_W-1:0]      resp_rdata;
    (* keep = "true" *) logic                   resp_last;
    (* keep = "true" *) logic                   resp_error;

    // ----- Main memory port A -----
    logic                    mem_en;
    logic [ENTRY_ADDR_W-1:0] mem_entry_addr;
    logic [DATA_W/8-1:0]     mem_byte_we;
    logic [DATA_W-1:0]       mem_wdata;
    logic [DATA_W-1:0]       mem_rdata;
    logic                    mem_rvalid;

    icache #(
        .S                              (32),
        .E                              (4),
        .B                              (CACHE_LINE_BYTES),
        .REP_DATA_W                     (DATA_W),
        .BURST_LEN_W                    (BURST_LEN_W)
    ) u_icache (
        // Clock & reset
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Fetch interface
        .pc_if_i                        (pc_if_i),
        .branch_cache_miss_i             (branch_cache_miss_i),
        .branch_op_ex_i                  (branch_op_ex_i),
        .instr_if_o                     (instr_if_o),
        .instr_hit_if_o                 (instr_hit_if_o),

        // Request interface
        .req_valid_o                    (req_valid),
        .req_ready_i                    (req_ready),
        .req_addr_o                     (req_addr),
        .req_len_o                      (req_len),

        // Response interface
        .resp_valid_i                   (resp_valid),
        .resp_ready_o                   (resp_ready),
        .resp_rdata_i                   (resp_rdata),
        .resp_last_i                    (resp_last),
        .resp_error_i                   (resp_error)
    );

    main_mem_ctlr #(
        .MEM_SIZE                       (MEM_SIZE),
        .DATA_W                         (DATA_W),
        .BURST_LEN_W                    (BURST_LEN_W)
    ) u_main_mem_ctlr (
        // Clock & reset
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Read-only instruction requests
        .req_valid_i                    (req_valid),
        .req_ready_o                    (req_ready),
        .req_addr_i                     (req_addr),
        .req_write_i                    (1'b0),
        .req_wdata_i                    ({DATA_W{1'b0}}),
        .req_byte_en_i                  ({(DATA_W/8){1'b0}}),
        .req_len_i                      (req_len),

        // Response interface
        .resp_valid_o                   (resp_valid),
        .resp_ready_i                   (resp_ready),
        .resp_last_o                    (resp_last),
        .resp_error_o                   (resp_error),
        .resp_rdata_o                   (resp_rdata),

        // Memory interface
        .mem_en_o                       (mem_en),
        .mem_entry_addr_o               (mem_entry_addr),
        .mem_byte_we_o                  (mem_byte_we),
        .mem_wdata_o                    (mem_wdata),
        .mem_rdata_i                    (mem_rdata),
        .mem_rvalid_i                   (mem_rvalid)
    );

    (* keep_hierarchy = "yes" *)
    main_mem #(
        .MEM_SIZE                       (MEM_SIZE),
        .DATA_W                         (DATA_W)
    ) u_main_mem (
        // Clock & reset
        .clk_i                          (clk_i),
        .reset_i                        (reset_i),

        // Port A
        .en_a_i                         (mem_en),
        .addr_a_i                       (mem_entry_addr),
        .byte_we_a_i                    (mem_byte_we),
        .wdata_a_i                      (mem_wdata),
        .rdata_a_o                      (mem_rdata),
        .rvalid_a_o                     (mem_rvalid),

        // Unused port B
        .en_b_i                         (1'b0),
        .addr_b_i                       ({ENTRY_ADDR_W{1'b0}}),
        .byte_we_b_i                    ({(DATA_W/8){1'b0}}),
        .wdata_b_i                      ({DATA_W{1'b0}}),
        .rdata_b_o                      (),
        .rvalid_b_o                     ()
    );
`else
    instr_mem u_instr_mem (
        .addr                           (pc_if_i),
        .rd_o                           (instr_if_o),
        .instr_hit_if_o                  (instr_hit_if_o),
        .ic_repl_permit_o               ()
    );
`endif

    data_mem u_data_mem (
        // Clock & control inputs
        .clk_i                          (clk_i),
        .WE                             (mem_write_mem_i),
        .width_src                      (width_src_mem_i),

        // Address & write data inputs
        .A                              (alu_result_mem_i),
        .WD                             (write_data_mem_i),

        // Read data output
        .RD                             (read_data_mem_o)
    );

endmodule
