# Bare-metal processor software

- Build RV32I + Zicsr programs (`ilp32`) with [Makefile](Makefile) and the rules in `mk/`.
- Use [the test driver](../scripts/test_driving/README.md) and [the FPGA flow](../scripts/fpga/README.md) on the host to run the resulting images.
- Run the commands below from `sw/`.

## Build

```sh
git submodule update --init --recursive -- benchmarks/coremark
make -j4
make asm c MEM_DATA_WIDTHS="32 64 128"
make coremark_smoke
make coremark_benchmark COREMARK_ITERATIONS=1000
```

- `make` builds all programs and test images. Only CoreMark targets require the submodule.
- `CROSS_COMPILE` defaults to `riscv64-unknown-elf-` for GCC, objcopy, objdump and nm.
- `make clean` removes all generated outputs. `asm-clean`, `c-clean`, `coremark-clean` and `images-clean` remove the corresponding outputs under `sw/build/`.
- Keep program names unique across groups. Both host tools select programs by name.

| Target | Source under `sw/` | Output under `sw/build/` |
| --- | --- | --- |
| `asm` | `tests/asm/<program>/` | `asm/<program>/` |
| `c` | `tests/c/<program>/` | `c/<program>/` |
| `coremark_smoke` | `benchmarks/coremark/` | `benchmarks/coremark_smoke/` |
| `coremark_benchmark` | `benchmarks/coremark/` | `benchmarks/coremark_benchmark/` |

## Runtime and images

- [platform/linker.ld](platform/linker.ld) places instructions at `0x00000000` and data at `0x20000000`. Each region holds 16 KiB.
- C and CoreMark use [platform/_start.s](platform/_start.s) to initialize `gp` and `sp`, clear `.bss` and `.sbss`, and call `main`. C tests share `build/platform/_start.o`.
- Assembly tests define their own `_start`. Shared test macros and headers live in `tests/common/`. CSR definitions live in `platform/csr_defs.h`.
- Each program produces `.elf`, `.dump`, `.text.hex` and `.main_mem.<width>.hex` files. C and CoreMark also produce `.data.hex` for initialized data.
- `MEM_DATA_WIDTHS` accepts space-separated powers of two of at least 32 bits and defaults to 64. Build the width matching `MEM_DATA_W` for cached execution.
- Packed images place the lowest-addressed instruction in the low 32 bits and zero-pad unused high lanes. Adding widths reuses existing ELFs.

## Memory test images

```sh
make images
make images MEM_SIZE=131072 MEM_DATA_WIDTHS="32 64 128"
make images-clean
```

- Run `make images` before `instr_mem` or `component_smoke`. This target uses Make and AWK without the RISC-V toolchain or CoreMark.
- Files use `build/images/<pattern>.<bytes>.<bits>.hex`. Each line holds one full-width entry. `blank` fills every entry with zero. `incrementing` stores the entry index starting at zero.
- Instruction and data memory always get a 16 KiB, 32-bit pair. The instruction-memory test uses `incrementing.16384.32.hex`.
- Main memory gets a pair for each width in `MEM_DATA_WIDTHS` (default 64). `MEM_SIZE` defaults to 131072 bytes and must hold a whole number of entries for every width.

## CoreMark

- `coremark` builds both modes. Smoke runs one iteration. Benchmark targets at least ten seconds and defaults to automatic calibration (`COREMARK_ITERATIONS=0`).
- Each build records compiler settings in `.flags`. Keep the `.text.hex.report_addr` file beside its instruction image. The testbench uses the address extracted by nm to generate `coremark_report.log`.
