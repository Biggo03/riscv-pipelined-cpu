//////////////////////////////////////////////
//             FUNCTIONAL MACROS            //
//////////////////////////////////////////////
`define CHECK(cond, msg, arg1=, arg2=) \
    assert(cond) else begin \
        $error(msg, arg1, arg2); \
        error_cnt++; \
    end

//////////////////////////////////////////////
//             TESTING MACROS               //
//////////////////////////////////////////////
`include "test_status_macros.sv"

//////////////////////////////////////////////
//             HIERARCHY MACROS             //
//////////////////////////////////////////////
`define DATA_PATH_HIER riscv_top_tb.u_riscv_top.u_pipelined_riscv_core.u_data_path
`define HAZARD_UNIT_HIER riscv_top_tb.u_riscv_top.u_pipelined_riscv_core.u_hazard_unit
`define CONTROL_UNIT_HIER riscv_top_tb.u_riscv_top.u_pipelined_riscv_core.u_control_unit
`define ICACHE_HIER riscv_top_tb.u_riscv_top.u_mem_top.u_icache
