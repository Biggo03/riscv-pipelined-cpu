`include "instr_macros.sv"
`include "control_macros.sv"

module performance_monitor (
    // general signals
    input logic        clk_i,
    input logic        reset_i,

    // op count related signals
    input logic        valid_wb_i,
    input logic        stall_wb_i,
    input logic [31:0] instr_wb_i,

    // load stall related signals
    input logic       load_stall_i,

    // branch related signals
    input logic [1:0]  pc_src_i,
    input logic [1:0]  branch_op_ex_i,
    input logic        pc_src_pred_ex_i,
    input logic        pc_src_res_ex_i,
    input logic        target_match_ex_i,

    // cache related signals
    input logic        instr_lookup_hit_i,
    input logic        flush_ex_i,

    // file handle
    input int          perf_dump_handle
);

    longint unsigned cycle_cnt;

    longint unsigned retire_cnt;
    longint unsigned alu_op_cnt;
    longint unsigned load_op_cnt;
    longint unsigned store_op_cnt;
    longint unsigned branch_op_cnt;
    longint unsigned conditional_branch_op_cnt;
    longint unsigned unconditional_branch_op_cnt;

    logic retire_wb;

    always_ff @(posedge clk_i) begin : cycle_monitor
        if (reset_i) cycle_cnt <= 0;
        else cycle_cnt <= cycle_cnt + 1;
    end

    always @(negedge clk_i) begin : op_monitor
        if (reset_i) begin
            retire_cnt                  <= 0;
            alu_op_cnt                  <= 0;
            load_op_cnt                 <= 0;
            store_op_cnt                <= 0;
            conditional_branch_op_cnt   <= 0;
            unconditional_branch_op_cnt <= 0;
        end else if (retire_wb & (instr_wb_i != `NOP_INSTR)) begin
            retire_cnt    <= retire_cnt + 1;

            unique case (instr_wb_i[6:0])
                // alu ops
                `R_TYPE_OP:      alu_op_cnt <= alu_op_cnt + 1;
                `I_TYPE_ALU_OP:  alu_op_cnt <= alu_op_cnt + 1;
                `AUIPC_OP:       alu_op_cnt <= alu_op_cnt + 1;
                `LUI_OP:         alu_op_cnt <= alu_op_cnt + 1;

                // branch ops
                `B_TYPE_OP:        conditional_branch_op_cnt <= conditional_branch_op_cnt + 1;
                `JAL_OP, `JALR_OP: unconditional_branch_op_cnt <= unconditional_branch_op_cnt + 1;

                // load ops
                `I_TYPE_LOAD_OP: load_op_cnt <= load_op_cnt +1;

                // store ops
                `S_TYPE_OP:      store_op_cnt <= store_op_cnt + 1;
            endcase
        end
    end

    assign retire_wb = valid_wb_i & ~stall_wb_i;
    assign branch_op_cnt = conditional_branch_op_cnt + unconditional_branch_op_cnt;

    longint unsigned load_stall_cnt;
    always @(negedge clk_i) begin : load_stall_monitor
        if (reset_i) begin
            load_stall_cnt <= 0;
        end else if (load_stall_i && instr_lookup_hit_i) begin
            load_stall_cnt <= load_stall_cnt + 1;
            `ifdef PERF_CYCLE_DUMP
                $fdisplay(perf_dump_handle, "cycle %0d: load stall", cycle_cnt);
            `endif
        end
    end

    longint unsigned branch_mispredict_cnt;
    longint unsigned conditional_direction_miss_cnt;
    longint unsigned conditional_target_miss_cnt;
    longint unsigned unconditional_direction_miss_cnt;
    longint unsigned unconditional_target_miss_cnt;
    longint unsigned branch_mispredict_stall_cycles;

    assign branch_mispredict_cnt = conditional_direction_miss_cnt + conditional_target_miss_cnt +
                                  unconditional_direction_miss_cnt + unconditional_target_miss_cnt;

    always @(negedge clk_i) begin : branch_monitor
        if (reset_i) begin
            conditional_direction_miss_cnt   <= 0;
            conditional_target_miss_cnt      <= 0;
            unconditional_direction_miss_cnt <= 0;
            unconditional_target_miss_cnt    <= 0;
            branch_mispredict_stall_cycles   <= 0;
        end else if (pc_src_i[1] && flush_ex_i) begin
            // Conditional direction misses take priority over target misses.
            case (branch_op_ex_i)
                `BRANCH: begin
                    if (pc_src_pred_ex_i != pc_src_res_ex_i)
                        conditional_direction_miss_cnt <= conditional_direction_miss_cnt + 1;
                    else if (pc_src_res_ex_i && ~target_match_ex_i)
                        conditional_target_miss_cnt <= conditional_target_miss_cnt + 1;
                end
                `JUMP: begin
                    // Jumps always predict taken; a cold target suppresses fetch redirection.
                    unconditional_target_miss_cnt <= unconditional_target_miss_cnt + 1;
                end
                default: begin end
            endcase
            branch_mispredict_stall_cycles <= branch_mispredict_stall_cycles + 1;
            `ifdef PERF_CYCLE_DUMP
                $fdisplay(perf_dump_handle, "cycle %0d: branch misprediction", cycle_cnt);
            `endif
        end else if (pc_src_i[1]) begin
            branch_mispredict_stall_cycles <= branch_mispredict_stall_cycles + 1;
        end
    end

    logic instr_lookup_hit_reg;
    logic flush_ex_reg;
    always_ff @(posedge clk_i) begin
        instr_lookup_hit_reg <= instr_lookup_hit_i;
        flush_ex_reg     <= flush_ex_i;
    end

    longint unsigned icache_miss_cnt;
    longint unsigned icache_miss_stall_cycles;
    always @(negedge clk_i) begin : icache_monitor
        if (reset_i) begin
            icache_miss_cnt <= 0;
            icache_miss_stall_cycles <= 0;
        end else if ((~instr_lookup_hit_i && instr_lookup_hit_reg) || (~instr_lookup_hit_i && flush_ex_reg)) begin
            icache_miss_cnt <= icache_miss_cnt + 1;
            icache_miss_stall_cycles <= icache_miss_stall_cycles + 1;
            `ifdef PERF_CYCLE_DUMP
                $fdisplay(perf_dump_handle, "cycle %0d: icache miss", cycle_cnt);
            `endif
        end else if (~instr_lookup_hit_i) begin
            icache_miss_stall_cycles <= icache_miss_stall_cycles + 1;
        end
    end

endmodule
