`timescale 1ns / 1ps
//==============================================================//
//  Module:       reset_sync
//  File:         reset_sync.sv
//  Description:  Asserts active-high reset asynchronously and
//                releases it synchronously to clk_i.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   SYNC_STAGES - number of synchronizer flip-flops
//
//  Notes:        SYNC_STAGES must be at least 2.
//                sync_reset_o starts asserted and deasserts after
//                SYNC_STAGES rising edges with async_reset_i low.
//==============================================================//

module reset_sync #(
    parameter int SYNC_STAGES = 2
) (
    input logic clk_i,
    input logic async_reset_i,

    output logic sync_reset_o
);

    (* ASYNC_REG = "TRUE" *)
    logic [SYNC_STAGES-1:0] reset_sync_r = '1;

    always_ff @(posedge clk_i, posedge async_reset_i) begin
        if (async_reset_i) begin
            reset_sync_r <= '1;
        end else begin
            reset_sync_r <= reset_sync_r << 1;
        end
    end

    assign sync_reset_o = reset_sync_r[SYNC_STAGES-1];

endmodule
