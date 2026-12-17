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
From this directory:

```bash
make
make asm
make c
make MEM_DATA_WIDTHS="32 64 128 256"
make clean
```

`MEM_DATA_WIDTHS` is a space-separated list of power-of-two entry widths in
bits, with a minimum of 32 and a default of 64. The build packs each
`<program>.text.hex` into `<program>.main_mem.<width>.hex` alongside the
original 32-bit instruction and data images. The lowest-addressed instruction
occupies the least significant bits and any unused high lanes in the final
entry are zero-filled. The main memory image contains instructions only.

Changing the width list adds or refreshes the selected images without
relinking the ELF. The clean targets remove images for all generated widths.
Build the image that matches `MEM_DATA_W` before running cached simulation
or synthesizing an FPGA design with preloaded main memory.

## CoreMark

Initialize the submodule with `git submodule update --init --recursive` from the
repository root, then run these commands from this directory:

```bash
make coremark
make coremark_smoke
make coremark_benchmark COREMARK_ITERATIONS=1000
make coremark-clean
```

Smoke runs one iteration. Benchmark requires at least ten seconds and defaults
to automatic calibration (`COREMARK_ITERATIONS=0`).

Build outputs go in `benchmark_programs/<test_name>/`. Keep each image with its
`.text.hex.report_addr` file: it contains the report address extracted by `nm`,
which the testbench uses to generate `coremark_report.log`.
