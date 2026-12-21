`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_reset_ctlr_tb
//  File:         fpga_reset_ctlr_tb.sv
//  Description:  Checks startup and button reset through the wrapper.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//==============================================================//
`include "misc_tasks.sv"
`include "tb_macros.sv"

module fpga_reset_ctlr_tb;
    localparam int SYS_RST_CYCLES = 8;
    localparam int RESET_SYNC_STAGES = 2;
    localparam int OUTPUT_SYNC_STAGES = 2;
    localparam int RESET_RELEASE_CYCLES = RESET_SYNC_STAGES + SYS_RST_CYCLES + OUTPUT_SYNC_STAGES;

    logic ref_clk = 1'b0;
    logic sys_clk = 1'b0;
    logic sys_clk_lock = 1'b0;
    logic reset_btn = 1'b0;
    logic clk_reset;
    logic sys_reset;
    int error_cnt = 0;

    fpga_reset_ctlr u_fpga_reset_ctlr (
        .ref_clk_i      (ref_clk),
        .sys_clk_i      (sys_clk),
        .sys_clk_lock_i (sys_clk_lock),
        .reset_btn_i    (reset_btn),
        .clk_reset_o    (clk_reset),
        .sys_reset_o    (sys_reset)
    );

    always #5 ref_clk = ~ref_clk;
    always #4 sys_clk = ~sys_clk;

    task automatic check_reset_release;
        repeat (RESET_RELEASE_CYCLES - 1) begin
            @(posedge sys_clk);
            #1;
            `CHECK(sys_reset === 1'b1 && clk_reset === 1'b0,
                   "System reset released early or the MMCM reset was asserted")
        end
        @(posedge sys_clk);
        #1;
        `CHECK(sys_reset === 1'b0 && clk_reset === 1'b0,
               "System reset did not release after synchronization and hold")
    endtask

    initial begin
        dump_setup;

        #1;
        `CHECK(sys_reset === 1'b1 && clk_reset === 1'b0,
               "Incorrect wrapper startup outputs before either clock edge")
        repeat (6) begin
            @(negedge ref_clk);
            `CHECK(sys_reset === 1'b1 && clk_reset === 1'b0,
                   "Incorrect reset outputs while waiting for initial lock")
        end
        sys_clk_lock = 1'b1;
        wait (u_fpga_reset_ctlr.sys_clk_ready === 1'b1);
        `CHECK(sys_reset === 1'b1, "System reset released before the ready signal crossed clock domains")
        check_reset_release();

        @(negedge sys_clk);
        #1 reset_btn = 1'b1;
        #1;
        `CHECK(sys_reset === 1'b0, "Button asserted system reset between clock edges")
        repeat (OUTPUT_SYNC_STAGES - 1) begin
            @(posedge sys_clk);
            #1;
            `CHECK(sys_reset === 1'b0, "System reset asserted before the output synchronizer settled")
        end
        @(posedge sys_clk);
        #1;
        `CHECK(sys_reset === 1'b1 && clk_reset === 1'b0 &&
               u_fpga_reset_ctlr.sys_clk_ready === 1'b1,
               "Button reset must assert system reset while the clock stays ready")
        @(negedge sys_clk);
        reset_btn = 1'b0;
        check_reset_release();

        if (error_cnt == 0) $display("TEST PASSED");
        else                $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end

    initial begin
        #2000;
        `CHECK(1'b0, "FPGA reset wrapper test timed out")
        $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end
endmodule
