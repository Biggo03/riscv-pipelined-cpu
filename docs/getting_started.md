# Getting Started

1. Requirements
   - Python 3
   - Python packages from [scripts/requirements.txt](../scripts/requirements.txt)
   - Icarus Verilog >= 13
   - RISC-V GNU toolchain supporting rv32i_zicsr / ilp32
   - make
   - hexdump
   - GTKWave optional
   - Vivado optional for FPGA work

2. Set up Python from the repository root.

   ```sh
   python3 -m venv .venv
   source .venv/bin/activate
   python -m pip install -r scripts/requirements.txt
   ```

3. Build [bare-metal processor software](../sw/README.md) in `sw/`.

   ```sh
   cd sw
   git submodule update --init --recursive -- benchmarks/coremark
   make -j4
   ```

   Use `make images asm c` for the regressions below without CoreMark. For `component_smoke` alone, run `make images`.

4. Run the host-side regressions.

   ```sh
   cd ../scripts/test_driving
   ./test_driver.py -l
   ./test_driver.py -r component_smoke system_smoke c_smoke
   ```

5. Outputs
   - Processor images under `sw/build/{asm,c,benchmarks}/<program>/`
   - Simulation results under `sim_results/<test_name>/`
   - [FPGA builds](../scripts/fpga/README.md) under `build/fpga/` by default

RTL sources are organized under `rtl/core/`, `rtl/memory/`, `rtl/fpga/`, and
`rtl/common/`. The test driver discovers sources under `rtl/` and finds
module testbenches in the matching folders under `tb/module_tests/`.

For an external Vivado project, use `rtl/fpga/fpga_top.sv` as the FPGA top and
add `common/includes/` to the Verilog include path. See the [RTL module map](../rtl/README.md).
