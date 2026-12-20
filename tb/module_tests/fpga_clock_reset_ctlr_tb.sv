`timescale 1ns / 1ps
//==============================================================//
//  Module:       fpga_clock_reset_ctlr_tb
//  File:         fpga_clock_reset_ctlr_tb.sv
//  Description:  Checks startup, MMCM reset timing, and lock recovery.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//==============================================================//
`include "misc_tasks.sv"
`include "tb_macros.sv"

module fpga_clock_reset_ctlr_tb;
    localparam int MMCM_RST_CYCLES = 4;
    localparam int LOCK_QUAL_CYCLES = 5; // Leave time for a new loss to cross the synchronizer.
    localparam int WAIT_CLEAR_CYCLES = 4;

    logic ref_clk = 1'b0;
    logic sys_clk_lock = 1'b0;
    logic clk_reset;
    logic sys_clk_ready;
    logic lock_lost;
    int error_cnt = 0;

    fpga_clock_reset_ctlr #(
        .LOCK_QUAL_CYCLES (LOCK_QUAL_CYCLES),
        .MMCM_RST_CYCLES  (MMCM_RST_CYCLES)
    ) u_fpga_clock_reset_ctlr (
        .ref_clk_i       (ref_clk),
        .sys_clk_lock_i  (sys_clk_lock),
        .clk_reset_o     (clk_reset),
        .sys_clk_ready_o (sys_clk_ready),
        .lock_lost_o     (lock_lost)
    );

    always #5 ref_clk = ~ref_clk;

    task automatic check_wait_for_lock(input int cycles);
        repeat (cycles) begin
            @(negedge ref_clk);
            `CHECK(lock_lost === 1'b1 && sys_clk_ready === 1'b0 && clk_reset === 1'b0 &&
                   u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.WAIT_LOCK,
                   "Expected WAIT_LOCK with lock loss latched and clock unready")
        end
    endtask

    task automatic check_clock_reset;
        wait (clk_reset === 1'b1);
        repeat (MMCM_RST_CYCLES) begin
            @(negedge ref_clk);
            `CHECK(clk_reset === 1'b1 && sys_clk_ready === 1'b0,
                   "MMCM reset pulse ended early or clock reported ready during reset")
        end
        @(negedge ref_clk);
        `CHECK(clk_reset === 1'b0 && sys_clk_ready === 1'b0 &&
               u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.WAIT_LOCK,
               "MMCM reset did not end in WAIT_LOCK after %0d cycles", MMCM_RST_CYCLES)
    endtask

    // Returns on the first falling edge in QUALIFY_LOCK.
    task automatic check_wait_clear;
        wait (u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.WAIT_CLEAR);
        repeat (WAIT_CLEAR_CYCLES) begin
            @(negedge ref_clk);
            `CHECK(u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.WAIT_CLEAR &&
                   sys_clk_ready === 1'b0 && clk_reset === 1'b0,
                   "WAIT_CLEAR ended early or changed the clock outputs")
        end
        @(negedge ref_clk);
        `CHECK(u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.QUALIFY_LOCK &&
               lock_lost === 1'b0 && sys_clk_ready === 1'b0 && clk_reset === 1'b0,
               "WAIT_CLEAR did not advance to QUALIFY_LOCK with lock loss cleared")
    endtask

    task automatic check_lock_qualification;
        repeat (LOCK_QUAL_CYCLES - 1) begin
            @(negedge ref_clk);
            `CHECK(u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.QUALIFY_LOCK &&
                   sys_clk_ready === 1'b0 && clk_reset === 1'b0,
                   "Clock left qualification or reported ready early")
        end
        @(negedge ref_clk);
        `CHECK(u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.MONITOR &&
               sys_clk_ready === 1'b1 && clk_reset === 1'b0 && lock_lost === 1'b0,
               "Clock did not report ready after qualification")
    endtask

    // Called at a falling edge. The pulse starts 1 ns later and ends
    // 2 ns before the next rising edge of the 10 ns reference clock.
    task automatic pulse_lock_loss;
        `CHECK(sys_clk_lock === 1'b1 && lock_lost === 1'b0,
               "Short-pulse test must start with lock present and loss cleared")
        #1 sys_clk_lock = 1'b0;
        #1;
        `CHECK(lock_lost === 1'b1, "Short lock loss was missed before the next reference edge")
        #1 sys_clk_lock = 1'b1;
        #1;
        `CHECK(lock_lost === 1'b1, "Lock loss was not retained after the short pulse")
    endtask

    initial begin
        dump_setup;

        #1;
        `CHECK(lock_lost === 1'b1 && sys_clk_ready === 1'b0 && clk_reset === 1'b0,
               "Incorrect clock startup outputs before the first reference edge")
        check_wait_for_lock(6);
        sys_clk_lock = 1'b1;
        check_wait_clear();
        check_lock_qualification();

        // Hold lock low through the reset pulse and while waiting for relock.
        #1 sys_clk_lock = 1'b0;
        #1;
        `CHECK(lock_lost === 1'b1, "Sustained lock loss was not captured asynchronously")
        check_clock_reset();
        check_wait_for_lock(6);
        sys_clk_lock = 1'b1;
        check_wait_clear();
        check_lock_qualification();

        pulse_lock_loss();
        check_clock_reset();
        check_wait_clear();
        check_lock_qualification();

        // Start another recovery, then lose lock again during qualification.
        pulse_lock_loss();
        check_clock_reset();
        check_wait_clear();
        pulse_lock_loss();
        repeat (2) begin
            @(negedge ref_clk);
            `CHECK(u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.QUALIFY_LOCK &&
                   sys_clk_ready === 1'b0, "Clock reported ready before the qualification loss reached the FSM")
        end
        @(posedge ref_clk);
        #1;
        `CHECK(u_fpga_clock_reset_ctlr.clk_fsm_present_st === u_fpga_clock_reset_ctlr.CLK_RESET &&
               clk_reset === 1'b1 && sys_clk_ready === 1'b0,
               "Synchronized lock loss did not abort qualification and restart clock reset")
        check_clock_reset();
        check_wait_clear();
        check_lock_qualification();

        if (error_cnt == 0) $display("TEST PASSED");
        else                $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end

    initial begin
        #5000;
        `CHECK(1'b0, "Clock reset controller test timed out")
        $display("TEST FAILED (%0d errors)", error_cnt);
        $finish;
    end
endmodule
