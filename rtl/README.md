# RTL

Synthesizable SystemVerilog source for the processor, memory subsystem, and FPGA platform.

## Top Level

- [riscv_top.sv](riscv_top.sv) integrates the processor core and memory subsystem.

## Processor Core

[core/](core/) contains `pipelined_riscv_core.sv` and its processor-specific modules.

### Pipeline Stages

- `fetch_stage.sv`
- `decode_stage.sv`
- `execute_stage.sv`
- `memory_stage.sv`
- `writeback_stage.sv`

### Datapath and Control

- `data_path.sv`
- `control_unit.sv`
- `hazard_unit.sv`
- `main_decoder.sv`
- `alu_decoder.sv`
- `width_decoder.sv`
- `write_decoder.sv`

### Branch Prediction and Control

- `branch_processing_unit.sv`
- `branch_predictor.sv`
- `branch_control_unit.sv`
- `branch_resolution_unit.sv`
- `branching_buffer.sv`
- `local_predictor.sv`
- `ghr.sv`

### CSR

- `csr_decoder.sv`
- `csr_alu.sv`
- `csr_regfile.sv`

### Execution and Register File

- `alu.sv`
- `reg_file.sv`
- `imm_extend.sv`
- `reduce.sv`

## Memory and Cache

[memory/](memory/) contains the memory subsystem and instruction-cache RTL.
`memory/mem_top.sv` connects the core to separate instruction and data memories.
The instruction cache uses the [memory transaction interface](../docs/memory_docs/memory_interface.md)
to read backing RAM. Define `NO_ICACHE` to use direct instruction memory.

## FPGA Platform

[fpga/](fpga/) contains `fpga_top.sv`, the clock generator, and the reset controllers.

## Shared Building Blocks

[common/](common/) contains `adder.sv`, `flop.sv`, `bit_sync.sv`, and `reset_sync.sv`.
