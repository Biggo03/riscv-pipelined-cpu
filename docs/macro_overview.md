# Macro Overview

Quick reference for compile-time macros that must be provided externally.

| Macro | Purpose | Where Used | Effect | Where It Comes From |
| --- | --- | --- | --- | --- |
| `NO_ICACHE` | Bypasses the instruction cache | `rtl/memory/mem_top.sv` | Selects direct `instr_mem` | Optional compile-time define |
| `INSTR_HEX_FILE` | Specifies the 32-bit instruction image | `rtl/memory/instr_mem.sv`, CoreMark report task | Initializes direct instruction memory and identifies the CoreMark report address file | Added by the test driver when an instruction image is available |
| `MAIN_MEM_HEX` | Specifies the backing RAM image | `rtl/memory/main_mem.sv` | Initializes RAM with one hex word per entry | Optional compile-time define. The test driver selects a precompiled image for the effective width in cached system tests. |
| `DATA_HEX_FILE` | Specifies the data-memory image | `rtl/memory/data_mem.sv` | Supplies the file used by `$readmemh` for data memory | Added by the test driver when a data image is available |
| `DUMP_FILE` | Specifies the VCD waveform filename | `tb/common/misc_tasks.sv` | Sets the waveform output file | Added by the test driver |
| `DUMP_PATH` | Specifies the simulation output directory | System-test dump and monitoring code | Sets the location of simulation logs and dump files | Added by the test driver |
| `PIPELINE_DUMP` | Enables detailed pipeline dumping | System-test monitoring code | Enables per-cycle pipeline state dumps | Optional compile-time define |
| `PERF_CYCLE_DUMP` | Enables detailed performance-event logging | `tb/system_test/monitors/performance_monitor.sv` | Logs cycle-level stalls, misses, branch mispredicts, and related events | Optional compile-time define |
| `BRANCH_TRACE_DUMP` | Enables per-branch CSV tracing | `tb/system_test/riscv_top_tb.sv`, `tb/system_test/monitors/branch_trace_monitor.sv` | Writes `branch_trace.csv` under `DUMP_PATH` for valid branches advancing out of EX | Optional compile-time define |
| `C_PROGRAM` | Identifies a test as a C program | System-test infrastructure | Enables C-program-specific simulation behavior where supported | Added by the test driver for tests tagged `c_program` |
| `MAX_CYCLES` | Sets the system-test cycle timeout | `tb/system_test/riscv_top_tb.sv`, `tb/system_test/monitors/test_completion_monitor.sv` | Passed as the monitor's timeout parameter; times out when the cycle count exceeds this value; defaults to `500000` | Optional test-catalog or command-line define |
| `COREMARK_REPORT` | Extracts the CoreMark RAM report | System-test report task | Reads the generated address file and writes `coremark_report.log` at completion | Enabled in the CoreMark test-catalog entries |

## Configuration Macros

[`configuration_macros.sv`](../common/includes/configuration_macros.sv) defines
overridable hardware defaults for the processor top level. The top level
passes configuration to subordinate modules through parameters.

The test driver applies command-line defines over catalog defines over header
defaults. An optional `// Allowed values: ...` comment immediately below a
define lists the comma-separated values the driver accepts.

| Macro | Purpose | Where Used | Effect |
| --- | --- | --- | --- |
| `MEM_DATA_W` | Selects the main memory entry and I-cache refill width | `rtl/riscv_top.sv` | Defaults to 64 bits |
| `MEM_SIZE` | Sets main memory capacity in bytes | `rtl/riscv_top.sv` | Defaults to 128 KiB |

## Macro Files

Static macros are defined in:

- [`common/includes/control_macros.sv`](../common/includes/control_macros.sv)
- [`common/includes/instr_macros.sv`](../common/includes/instr_macros.sv)
- [`common/includes/csr_macros.sv`](../common/includes/csr_macros.sv)
- [`tb/common/tb_macros.sv`](../tb/common/tb_macros.sv)
