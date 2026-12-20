`timescale 1ns / 1ps
`include "misc_tasks.sv"
`include "tb_macros.sv"

//==============================================================//
//  Module:       branching_buffer_tb
//  File:         branching_buffer_tb.sv
//  Description:  Testbench for the branching_buffer module.
//
//                 This testbench verifies:
//                   - Branch target buffer initialization and indexed readback
//                   - Local predictor update and reset behavior
//                   - Combined target and prediction updates after branch changes
//
//  Author:       Viggo Wozniak
//  Project:      RISC-V Processor
//  Repository:   https://github.com/Biggo03/RISC-V-Pipelined
//
//  Parameters:   None.
//
//  Notes:        Exercises entries across the full 1024-entry buffer space.
//==============================================================//
module branching_buffer_tb();

    localparam logic [7:0] LP_RESET_ROW = {4{2'b01}};

    logic        clk;
    logic        reset;
    logic        stall_ex;
    logic [31:0] pc_target_e;
    logic [9:0]  pc_f;
    logic [9:0]  pc_e;
    logic [1:0]  local_src_if;
    logic [1:0]  local_src_ex;
    logic [1:0]  branch_op_e;
    logic [1:0]  branch_op_f;
    logic        pc_src_res_e;
    logic        target_match;
    logic        pc_src_pred_f;
    logic [31:0] pred_pc_target_f;
    logic        pred_pc_target_valid_f;

    int error_cnt;

    branching_buffer u_DUT (
        .clk_i                          (clk),
        .reset_i                        (reset),
        .stall_ex_i                     (stall_ex),
        .pc_target_ex_i                  (pc_target_e),
        .pc_if_i                         (pc_f),
        .pc_ex                           (pc_e),
        .local_src_if_i                  (local_src_if),
        .local_src_ex_i                  (local_src_ex),
        .pc_src_res_ex_i                 (pc_src_res_e),
        .target_match_i                 (target_match),
        .branch_op_if_i                 (branch_op_f),
        .branch_op_ex_i                  (branch_op_e),
        .pc_src_pred_if_o                (pc_src_pred_f),
        .pred_pc_target_if_o             (pred_pc_target_f),
        .pred_pc_target_valid_if_o       (pred_pc_target_valid_f)
    );

    always begin
        clk = ~clk; #5;
    end

    initial begin

        dump_setup;
        error_cnt = 0;

        //Initialize
        clk = 0; reset = 1; pc_target_e = 0; pc_f = 0; pc_e = 0; local_src_if = 0; local_src_ex = 0;
        pc_src_res_e = 0; target_match = 0; branch_op_e = 0; branch_op_f = `NON_BRANCH;
        stall_ex = 0;

        #100;
        reset = 0;

        #100;
        // Jump direction bypasses every freshly reset history counter.
        for (int history = 0; history < 4; history++) begin
            local_src_if = 2'(history);
            branch_op_f = `JUMP;
            #1;
            `CHECK(pc_src_pred_f === 1, "[%t] Jump must predict taken after reset", $time)
            `CHECK(pred_pc_target_valid_f === 0, "[%t] Cold jump target must be invalid", $time)
            branch_op_f = `BRANCH;
            #1;
            `CHECK(pc_src_pred_f === 0, "[%t] Conditional branch must use its counter", $time)
        end
        local_src_if = 0;
        branch_op_f = `NON_BRANCH;
        #2;
        branch_op_e[0] = 1;

        //Start by populating entries with target addresses
        for (int i = 0; i < 1024; i++) begin
            pc_e = i;
            pc_target_e = i;
            #10;
        end

        branch_op_e[0] = 0;
        target_match = 1;

        //Check if correct address is fetched by pc_f
        for (int i = 0; i < 1024; i = i + 1) begin
            pc_f = i;
            #10;
            `CHECK(pred_pc_target_f === i, "[%t] Incorrect target address", $time)
            `CHECK(pred_pc_target_valid_f === 1, "[%t] Learned target must be valid", $time)
        end

        //Check to see if branch updates work correctly (Should be in WU)
        pc_e = 0; pc_f = 0; local_src_if = 0; local_src_ex = 0; branch_op_e[0] = 1; pc_src_res_e = 1;
        #10;
        `CHECK(pc_src_pred_f === 1, "[%t] Local predictor transition failed (first)", $time)

        //Put back into WU
        pc_src_res_e = 0;
        #10;
        `CHECK(pc_src_pred_f === 0, "[%t] Local predictor transition failed (third)", $time)

        //Put 1st index into strongly taken state
        pc_src_res_e = 1;
        #20;

        //Put scond index local predictor into WT
        pc_e = 1;
        #21;

        //Trigger reset of first indexed local predictor
        pc_e = 0; target_match = 0; pc_target_e = 1000; pc_src_res_e = 0;
        #1;
        `CHECK(u_DUT.target_update === 1'b1, "[%t] Target update must assert before the clock edge", $time)
        `CHECK(pc_src_pred_f === 1'b1 && pred_pc_target_f === 32'd0,
               "[%t] Target and prediction must hold until the replacement edge", $time)
        @(posedge clk);
        #1;
        `CHECK(pc_src_pred_f === 0 && pred_pc_target_f == 1000, "[%t] Local reset failed (first)", $time)


        //Ensure no other predictors changes
        pc_f = 1;
        #10;
        `CHECK(pc_src_pred_f === 1, "[%t] Local reset failed (second)", $time)

        //Ensure taking correct local predictor based on local_src
        pc_e = 100; pc_target_e = 1001; local_src_if = 1; local_src_ex = 1; target_match = 0; pc_src_res_e = 1;
        #10;
        `CHECK(pc_src_pred_f === 0 && pred_pc_target_f == 1, "[%t] local_src indexed incorrectly", $time)

        //Test to see if replacement for PCE100 worked correctly, and if local predictor updated properly
        //
        target_match = 1; pc_f = 100;
        #20;
        `CHECK(pc_src_pred_f === 1 && pred_pc_target_f === 1001, "[%t] Incorrect local branch update on change (first)", $time)

        //Ensure other local predictors not changed
        local_src_if = 0; local_src_ex = 0; pc_src_res_e = 0;
        #10;
        `CHECK(pc_src_pred_f === 0 && pred_pc_target_f === 1001, "[%t] Incorrect local branch update on change (second)", $time)

        pc_src_res_e = 1;
        #20; //Wait two cycles for local predictor to be in weakly taken
        `CHECK(pc_src_pred_f === 1 && pred_pc_target_f === 1001, "[%t] Incorrect local branch update on change (second)", $time)

        // Jump fetches still train the selected counter when they reach EX.
        @(negedge clk);
        pc_f = 500;
        pc_e = 500;
        local_src_if = 3;
        local_src_ex = 3;
        branch_op_f = `JUMP;
        branch_op_e = `JUMP;
        pc_src_res_e = 1;
        target_match = 1;
        @(posedge clk);
        #1;
        branch_op_f = `BRANCH;
        #1;
        `CHECK(pc_src_pred_f === 1, "[%t] Jump must still train its direction counter", $time)

        // A new target resets counters while jump prediction remains taken.
        @(negedge clk);
        branch_op_f = `JUMP;
        target_match = 0;
        pc_target_e = 2000;
        #1;
        `CHECK(u_DUT.target_update === 1'b1, "[%t] Target mismatch must assert update combinationally", $time)
        `CHECK(u_DUT.lp_data[500][7:6] === 2'b10, "[%t] Direction counter reset must remain synchronous", $time)
        @(posedge clk);
        #1;
        `CHECK(pc_src_pred_f === 1 && pred_pc_target_f === 2000, "[%t] Jump override must survive target reset", $time)
        `CHECK(u_DUT.lp_data[500] === LP_RESET_ROW, "[%t] Target replacement must reset all four history counters", $time)
        branch_op_f = `BRANCH;
        #1;
        `CHECK(pc_src_pred_f === 0, "[%t] Target reset must still reset direction counters", $time)

        // Training resumes at the first edge after the mismatch clears.
        @(negedge clk);
        target_match = 1;
        #1;
        `CHECK(u_DUT.target_update === 1'b0, "[%t] Target update must clear without waiting for a clock", $time)
        @(posedge clk);
        #1;
        `CHECK(pc_src_pred_f === 1, "[%t] Delayed reset must not discard the next training update", $time)

        // A global reset invalidates targets without clearing target RAM.
        @(negedge clk);
        reset = 1;
        branch_op_e = `NON_BRANCH;
        @(posedge clk);
        #1;
        `CHECK(pred_pc_target_valid_f === 0, "[%t] Reset must invalidate learned targets", $time)
        @(negedge clk);
        reset = 0;
        branch_op_e = `JUMP;
        target_match = 1;
        @(posedge clk);
        #1;
        `CHECK(pred_pc_target_valid_f === 1 && pred_pc_target_f === 2000, "[%t] Matching retained target must become valid again", $time)

        // Train the saved EX history while IF independently reads another history.
        for (int if_history = 0; if_history < 4; if_history++) begin
            for (int ex_history = 0; ex_history < 4; ex_history++) begin
                @(negedge clk);
                pc_e = 10'(700 + 4 * if_history + ex_history);
                pc_f = pc_e;
                local_src_if = 2'(if_history);
                local_src_ex = 2'(ex_history);
                branch_op_f = `BRANCH;
                branch_op_e = `BRANCH;
                pc_src_res_e = 1;
                @(posedge clk);
                #1;
                branch_op_e = `NON_BRANCH;
                #1;
                `CHECK(pc_src_pred_f === (if_history == ex_history), "[%t] IF must read its own history counter", $time)
                for (int history = 0; history < 4; history++) begin
                    local_src_if = 2'(history);
                    #1;
                    `CHECK(pc_src_pred_f === (history == ex_history), "[%t] Only the saved EX history counter should train", $time)
                end
            end
        end

        // A held branch must not train, either before or after its first update.
        @(negedge clk);
        pc_e = 900;
        pc_f = 900;
        local_src_if = 2;
        local_src_ex = 2;
        branch_op_e = `BRANCH;
        pc_src_res_e = 1;
        stall_ex = 1;
        repeat (3) begin
            @(posedge clk);
            #1;
            `CHECK(u_DUT.lp_we === 1'b0 && pc_src_pred_f === 0, "[%t] Stalled branch must not train a fresh counter", $time)
        end
        @(negedge clk);
        stall_ex = 0;
        @(posedge clk);
        #1;
        `CHECK(pc_src_pred_f === 1, "[%t] Counter must train when EX advances", $time)

        @(negedge clk);
        stall_ex = 1;
        repeat (3) begin
            @(posedge clk);
            #1;
            `CHECK(u_DUT.lp_we === 1'b0, "[%t] Stalled branch must keep training disabled", $time)
        end
        @(negedge clk);
        stall_ex = 0;
        pc_src_res_e = 0;
        @(posedge clk);
        #1;
        `CHECK(pc_src_pred_f === 0, "[%t] Stall cycles must not saturate the counter", $time)

        if (error_cnt != 0) $fatal(1, "Branching buffer checks failed: %0d", error_cnt);
        $display("TEST PASSED");
        $finish;

    end

endmodule
