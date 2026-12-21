`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_sys_reset_ctlr_tb
//  File:         fpga_sys_reset_ctlr_tb.sv
//  Description:  Checks system reset assertion and release timing.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//==============================================================//
`include "misc_tasks.sv"
`include "tb_macros.sv"

module fpga_sys_reset_ctlr_tb;
    localparam int SYS_RST_CYCLES = 3;
    localparam int RESET_SYNC_STAGES = 2;
    localparam int OUTPUT_SYNC_STAGES = 2;
    localparam int RESET_RELEASE_CYCLES = RESET_SYNC_STAGES + SYS_RST_CYCLES + OUTPUT_SYNC_STAGES;

    logic sys_clk = 1'b0;
    logic reset_btn = 1'b0;
    logic sys_clk_ready = 1'b0;
    logic lock_lost = 1'b1;
    logic sys_reset;
    int error_cnt = 0;

    fpga_sys_reset_ctlr #(
        .SYS_RST_CYCLES (SYS_RST_CYCLES)
    ) u_fpga_sys_reset_ctlr (
        .sys_clk_i       (sys_clk),
        .reset_btn_i     (reset_btn),
        .sys_clk_ready_i (sys_clk_ready),
        .lock_lost_i     (lock_lost),
        .sys_reset_o     (sys_reset)
    );

    always #5 sys_clk = ~sys_clk;

    task automatic check_reset_assertion;
        `CHECK(sys_reset === 1'b0, "System reset asserted between clock edges")
        repeat (OUTPUT_SYNC_STAGES - 1) begin
            @(posedge sys_clk);
            #1;
            `CHECK(sys_reset === 1'b0, "System reset asserted before the output synchronizer settled")
        end
        @(posedge sys_clk);
        #1;
        `CHECK(sys_reset === 1'b1, "System reset did not assert after output synchronization")
    endtask

    // Count from request deassertion, including edges already checked for a short pulse.
    task automatic check_reset_release(input int elapsed_cycles = 0);
        repeat (RESET_RELEASE_CYCLES - elapsed_cycles - 1) begin
            @(posedge sys_clk);
            #1;
            `CHECK(sys_reset === 1'b1, "System reset released before synchronization and hold completed")
        end
        @(posedge sys_clk);
        #1;
        `CHECK(sys_reset === 1'b0, "System reset did not release after synchronization and hold")
    endtask

    initial begin
        dump_setup;

        #1;
        `CHECK(sys_reset === 1'b1, "System reset must be asserted before the first clock edge")
        repeat (5) begin
            @(negedge sys_clk);
            `CHECK(sys_reset === 1'b1, "System reset released during startup without a ready clock")
        end
        lock_lost = 1'b0;
        repeat (RESET_RELEASE_CYCLES) begin
            @(negedge sys_clk);
            `CHECK(sys_reset === 1'b1, "Clearing lock loss released reset while the clock was unready")
        end
        sys_clk_ready = 1'b1;
        check_reset_release();

        // Keep readiness high to isolate the lock-loss input.
        #1 lock_lost = 1'b1;
        #1;
        check_reset_assertion();
        repeat (8) begin
            @(negedge sys_clk);
            `CHECK(sys_reset === 1'b1, "System reset released during sustained lock loss")
        end
        lock_lost = 1'b0;
        check_reset_release();

        // The complete loss pulse fits between two rising system-clock edges.
        @(negedge sys_clk);
        #1 lock_lost = 1'b1;
        #1;
        `CHECK(sys_reset === 1'b0, "Short lock loss asserted system reset between clock edges")
        #1 lock_lost = 1'b0;
        #1;
        check_reset_assertion();
        check_reset_release(OUTPUT_SYNC_STAGES);

        @(negedge sys_clk);
        #1 reset_btn = 1'b1;
        #1;
        check_reset_assertion();
        @(negedge sys_clk);
        reset_btn = 1'b0;
        check_reset_release();

        if (error_cnt == 0) $display("TEST PASSED");
        else                $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end

    initial begin
        #2000;
        `CHECK(1'b0, "System reset controller test timed out")
        $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end
endmodule
