# FPGA build

Run the flow from the repository root with Vivado and GNU `sha256sum` on
`PATH`. Set the board, clocks, program, cache and run names in
[`config.tcl`](config.tcl).

Run the complete build with [`run.sh`](run.sh). It stops at the bitstream
unless you explicitly request programming.

```sh
./scripts/fpga/run.sh
./scripts/fpga/run.sh -program
```

The executable forwards the options below to `run_flow.tcl`. Direct Vivado
invocations default to synthesis.

```sh
vivado -mode batch -source scripts/fpga/run_flow.tcl
vivado -mode batch -source scripts/fpga/run_flow.tcl -tclargs -target_stage impl
vivado -mode batch -source scripts/fpga/run_flow.tcl -tclargs -target_stage bitstream -o build/test
```

| Option | Effect |
| --- | --- |
| `-target_stage synth\|impl\|bitstream` | Selects the last build stage. |
| `-o DIR` | Overrides the output directory relative to the working directory. The default is `build/fpga` under the repository root. |
| `-force` | Recreates the Vivado project and rebuilds through the requested stage. |
| `-program` | Builds or reuses a timing-checked bitstream and programs the device. |
| `-program -bit FILE.bit` | Programs the specified file directly. Bypasses the build, manifest and timing checks. Cannot be combined with build options. |

## Reuse and outputs

Use a dedicated output directory per build configuration and run one build
at a time per directory. The flow manages the Vivado project under `project/`.
It can recreate that project if its manifest is missing or incompatible,
the FPGA part or Vivado version changes, or `-force` is supplied.

The flow records completed stages in `build_manifest.tcl` under the output
directory. It compares resolved settings and SHA-256 hashes of the build
scripts, source files, constraints, includes and selected memory images.
A clock change invalidates the clock IP and downstream stages. An RTL change
invalidates synthesis and its dependents. Changing implementation settings
preserves synthesis. Use `-force` for changes outside the tracked inputs,
including manual edits to Vivado project settings.

Missing reports in `reports/synth/` or `reports/impl/` can be regenerated
from valid checkpoints. A routed design that fails timing retains its
reports and blocks bitstream generation. The exported bitstream is
`<output_dir>/<impl_run_name>/artifacts/<top_module>.bit`.
Old files can remain on disk after invalidation. Use `-program` without
`-bit` to check that the artifact is current before programming.
