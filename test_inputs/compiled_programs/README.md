# Program Build Flow

## Target
ISA: rv32i_zicsr
ABI: ilp32
Toolchain: $(CROSS_COMPILE){gcc,objcopy,objdump,nm}

## Memory Layout
IMEM 0x00000000, 16 KiB (through 0x00003FFF)
DMEM 0x20000000, 16 KiB (through 0x20003FFF)

.text/.init      -> IMEM / .text.hex
.rodata/.data/
.sdata           -> DMEM / .data.hex
.bss/.sbss       -> zeroed by _start.s

## Runtime
C programs enter through _start.s:
- initialize gp
- initialize sp
- clear .bss/.sbss
- call main

Assembly tests provide their own _start.

## Usage
make
make asm
make c
make clean

## CoreMark

Initialize the submodule with `git submodule update --init --recursive` from the
repository root, then run these commands from this directory:

```bash
make coremark
make coremark-smoke
make coremark-benchmark COREMARK_ITERATIONS=1000
make coremark-clean
```

Smoke runs one iteration. Benchmark requires at least ten seconds and defaults
to automatic calibration (`COREMARK_ITERATIONS=0`).

Build outputs go in `benchmark_programs/<test_name>/`. Keep each image with its
`.text.hex.report_addr` file: it contains the report address extracted by `nm`,
which the testbench uses to generate `coremark_report.log`.
