# RISC-V Processor Project

A from-scratch RV32I + Zicsr processor implemented in SystemVerilog, developed to explore computer architecture, pipelining, caching, verification, and performance analysis through hands-on design.

## Overview

The processor currently includes:

- Five-stage pipelined execution
- Hazard detection and forwarding
- Two-level branch prediction
- L1 instruction cache
- RV32I instruction support with Zicsr
- Bare-metal C and assembly program support
- Cycle-accurate performance monitoring
- Python-based regression and test automation
- Hardware-validated on a Zybo Z7-10 FPGA

The RTL and testbench are the source of truth for detailed implementation behavior. Documentation is intentionally kept focused on workflows, interfaces, and non-obvious project conventions.

## Repository Structure

- **rtl/** – `riscv_top.sv` and RTL organized under `core/`, `memory/`, `fpga/`, and `common/`
- **tb/** – Subsystem directories under `module_tests/`, full-system tests under `system_test/`, and shared utilities under `common/`
- **include/** – Shared RTL include files
- **scripts/** – Host-side simulation, FPGA builds, code generation and debugging
- **sw/** – Bare-metal processor software, platform startup, tests and benchmarks. Make generates images under `sw/build/`.
- **docs/** – Active project documentation and roadmap
- **archive/** – Legacy files retained for reference

## Getting Started

See [docs/getting_started.md](docs/getting_started.md) for environment setup, program builds, and common regression commands.

Useful references:

- [RTL module map](rtl/README.md)
- [Verification flow](docs/core_docs/verification.md)
- [Supported instructions](docs/core_docs/supported_instructions.md)
- [Program build flow](sw/README.md)
- [FPGA build flow](scripts/fpga/README.md)
- [Compile-time macros](docs/macro_overview.md)
- [Memory transaction interface](docs/memory_docs/memory_interface.md)
- [Project roadmap](docs/roadmap.md)
