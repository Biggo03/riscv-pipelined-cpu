# FPGA build

- Add Vivado and GNU `sha256sum` to `PATH`.
- Set the FPGA part, clocks, test program, cache and run names in [`config.tcl`](config.tcl).
- From `sw/`, build [processor images](../../sw/README.md) with `make asm`, `make c` or `make coremark`.
- Use a unique program name under `sw/build/{asm,c,benchmarks}/`. Cached builds require the matching `.main_mem.<width>.hex` image.
- The resolver uses `<program>.text.hex` for instruction memory. Only assembly permits missing data images.

## Examples

Run the FPGA commands from the repository root.

- `./scripts/fpga/run.sh` runs synthesis.
- `./scripts/fpga/run.sh -target_stage impl -o build/demo` runs through routing in `build/demo`.
- `./scripts/fpga/run.sh -program` builds or reuses a bitstream and programs the FPGA.

## CLI options

| Option | Effect |
| --- | --- |
| `-target_stage STAGE` | Stops at `synth` (default), `impl`, or `bitstream`. |
| `-o DIR` | Overrides the output directory. Relative paths start at the working directory. |
| `-config FILE` | Selects a Tcl file defining `fpga_config`. Defaults to [`config.tcl`](config.tcl). |
| `-override_config` | Replaces saved settings with those from the selected config file. |
| `-force` | Rebuilds from scratch using the selected settings. |
| `-program` | Runs through bitstream generation and programs the FPGA if timing passes. |
| `-program -bit FILE.bit` | Programs an existing bitstream directly, skipping build and timing checks. |

## Configuration

- Without `-o`, the flow uses the config file’s `output_dir` relative to the repository root.
- **`build/fpga`** always uses the selected config file.
- **Other directories** save the first build’s settings in `build_manifest.tcl` and reuse them on subsequent runs.

## Reuse and outputs

- Run one build at a time per output directory.
- The manifest’s `git` dictionary records the full commit SHA, branch and dirty flag at the start of each build, including runs that reuse all outputs.
- Git metadata alone never triggers a rebuild. Use `-force` to rebuild every requested stage from the current checkout.
- Changes to settings, scripts, RTL, includes, constraints or memory images rebuild affected stages.
- `project/` contains the Vivado project.
- `reports/synth/` and `reports/impl/` contain stage reports. Timing failures preserve reports and block bitstream generation.
- `<impl_run_name>/artifacts/<top_module>.bit` contains the exported bitstream.
