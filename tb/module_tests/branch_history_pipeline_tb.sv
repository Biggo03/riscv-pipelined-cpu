`timescale 1ns / 1ps
//==============================================================//
//  Module:       branch_history_pipeline_tb
//  File:         branch_history_pipeline_tb.sv
//  Description:  Verify fetch history survives pipeline movement
//                and selects the counter trained at resolution.
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   N/A
//
//  Notes:        Exercises history changes, stalls, and flushes.
//==============================================================//
`include "control_macros.sv"

module branch_history_pipeline_tb;
    logic        clk = 0;
    logic        reset = 1;
    logic        instr_hit = 1;
    logic [31:0] pc_fi;
    logic [31:0] instr_fi;
    logic [1:0]  expected_de;
    logic [1:0]  expected_ex;
    bit          saw_history_change = 0;
    bit          saw_stall = 0;
    bit          saw_flush = 0;

    always #5 clk = ~clk;

    // Taken jumps surround a not-taken conditional branch so history keeps changing.
    always_comb begin
        case (pc_fi)
            0:       instr_fi = 32'h00100093; // addi x1, x0, 1
            4:       instr_fi = 32'h00c0006f; // jal x0, 16
            16:      instr_fi = 32'h00100463; // beq x0, x1, 24 (not taken)
            20:      instr_fi = 32'hff1ff06f; // jal x0, 4
            24:      instr_fi = 32'h00100f93; // Wrong-path marker
            default: instr_fi = 32'h00000013;
        endcase
    end

    pipelined_riscv_core u_core (
        .clk_i                          (clk),
        .reset_i                        (reset),
        .instr_fi_i                     (instr_fi),
        .instr_hit_fi_i                 (instr_hit),
        .read_data_mem_i                (32'b0),
        .pc_fi_o                        (pc_fi),
        .alu_result_mem_o               (),
        .write_data_mem_o               (),
        .width_src_mem_o                (),
        .branch_op_ex_o                 (),
        .branch_cache_miss_o            (),
        .mem_write_mem_o                ()
    );

    always @(posedge clk) begin
        // Sample before the edge updates GHR and pipeline registers.
        if (reset || u_core.flush_de)
            expected_de = 0;
        else if (u_core.stall_de)
            expected_de = u_core.u_data_path.local_src_de;
        else
            expected_de = u_core.local_src_fi;

        if (reset || u_core.flush_ex)
            expected_ex = 0;
        else if (u_core.stall_ex)
            expected_ex = u_core.local_src_ex;
        else
            expected_ex = u_core.u_data_path.local_src_de;

        if (!reset) begin
            assert (!$isunknown(pc_fi)) else $fatal(1, "Unknown fetch PC");
            if (u_core.stall_ex) saw_stall = 1;
            if (u_core.stall_ex)
                assert (u_core.u_branch_processing_unit.u_branch_predictor.u_branching_buffer.enable === 0)
                    else $fatal(1, "Stalled EX branch must not train its counter");
            if (u_core.flush_ex) saw_flush = 1;
            if (!u_core.stall_ex && u_core.branch_op_ex_o != `NON_BRANCH &&
                u_core.target_match_ex &&
                u_core.local_src_fi != u_core.local_src_ex) begin
                saw_history_change = 1;
                assert (u_core.u_branch_processing_unit.u_branch_predictor.u_branching_buffer.enable
                        === (4096'b1 << {u_core.pc_ex[11:2], u_core.local_src_ex}))
                    else $fatal(1, "Training used live history instead of saved fetch history");
            end
        end

        #1;
        assert (u_core.u_data_path.local_src_de === expected_de)
            else $fatal(1, "DE history lost alignment during pipeline movement");
        assert (u_core.local_src_ex === expected_ex)
            else $fatal(1, "EX history lost alignment during pipeline movement");
    end

    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        repeat (60) @(negedge clk);
        instr_hit = 0;
        repeat (5) @(negedge clk);
        instr_hit = 1;
        repeat (60) @(negedge clk);
        assert (saw_history_change && saw_stall && saw_flush)
            else $fatal(1, "History change/stall/flush coverage incomplete");
        assert (u_core.u_data_path.u_reg_file.RegisterArray[31] == 0)
            else $fatal(1, "Wrong-path instruction committed");
        reset = 1;
        repeat (2) @(negedge clk);
        $display("TEST PASSED: fetch history retained through resolution, stalls, and flushes");
        $finish;
    end
endmodule
