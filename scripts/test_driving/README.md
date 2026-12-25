# Overview

This flow drives **SystemVerilog tests** for RTL modules and **program tests** for the RISC-V processor using *Icarus Verilog*.
All regression and test information is defined in the [`test_catalog.yml`](test_catalog.yml), and tests are executed through [`test_driver.py`](test_driver.py).

The test driver supports running any combination of regressions and tests, accepts command-line defines, and produces organized output directories for each run.

---

# Usage

Basic command-line help is available with:

**./test_driver.py -h**

A typical command using all major options is:

**./test_driver.py -r [regressions] -t [tests] -D [defines] -o [output_dir]**

- `-r` specifies one or more regressions to run.
- `-t` adds individual tests (optional, can be used alone or with `-r`).
- `-D` passes compile-time defines to Icarus Verilog and overrides matching catalog defines.
- `-o` sets the output directory for test results.

The driver will execute all tests included in the selected regressions, along with any explicitly listed tests, applying all defines provided on the command line.

---

# Test Catalog

The test catalog (`test_catalog.yml`) defines all available regressions and tests.
It contains two main sections:

### regressions
Lists named regressions, each containing a group of tests to be executed together.

### tests
Defines individual tests, each specifying:
- **tb** – Path relative to `tb/module_tests/` for module tests or `tb/system_test/` for system tests.
- **defines** – Compile-time defines for this test.
- **tags** – Metadata used by the test driver.

**Note:** The most important tag is **`system`**, which indicates that the test uses a full program image.
The driver selects a unique program by directory name under `sw/build/asm/`,
`sw/build/c/` or `sw/build/benchmarks/`. It reports missing required images
and ambiguous names without invoking Make.

# Memory Images

Run `make images` from `sw/` before `instr_mem` or `component_smoke` to generate `build/images/incrementing.16384.32.hex`.

Start in `sw/` to build the program images before running system tests.

```bash
make asm MEM_DATA_WIDTHS="64 128"
cd ../scripts/test_driving
./test_driver.py -t branch_cache_stress_test -D MEM_DATA_W=128
```

- `MEM_DATA_W` comes from the command line, then the test catalog, then [`configuration_macros.sv`](../../common/includes/configuration_macros.sv). The header supplies the 64-bit default and lists the supported widths.
- Cached tests use `<program>.main_mem.<width>.hex`. A missing image fails the test before compilation. Override it with `-D MAIN_MEM_HEX=/path/to/image.hex`. Relative paths resolve from the repository root.
- `NO_ICACHE` uses `<program>.text.hex` directly. Data images are optional for assembly and required for C and CoreMark.
- Override instruction and data images with `-D INSTR_HEX_FILE=path DATA_HEX_FILE=path`. CoreMark also needs the instruction image’s `.report_addr` sidecar.

# RTL Discovery

The driver discovers `.sv` dependencies recursively under `rtl/` and generates
filelists without duplicate entries. Module names must match unique filenames,
and instance names must begin with `u_`.
