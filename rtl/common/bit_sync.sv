`timescale 1ns / 1ps
//==============================================================//
//  Module:       bit_sync
//  File:         bit_sync.sv
//  Description:  Synchronizes a single asynchronous level to clk_i.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   SYNC_STAGES - number of synchronizer flip-flops
//                INIT_VAL    - initial value of every stage
//
//  Notes:        SYNC_STAGES must be at least 2.
//                sync_bit_o is driven by the final stage.
//==============================================================//

module bit_sync #(
    parameter int   SYNC_STAGES = 2,
    parameter logic INIT_VAL    = 1'b0
) (
    input logic clk_i,
    input logic async_bit_i,

    output logic sync_bit_o
);

    (* ASYNC_REG = "TRUE" *)
    logic [SYNC_STAGES-1:0] sync_reg_r = {SYNC_STAGES{INIT_VAL}};

    always_ff @(posedge clk_i) begin
        sync_reg_r[0] <= async_bit_i;

        for (int i = 1; i < SYNC_STAGES; i++) begin
            sync_reg_r[i] <= sync_reg_r[i-1];
        end
    end

    assign sync_bit_o = sync_reg_r[SYNC_STAGES-1];

endmodule
