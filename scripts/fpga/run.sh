#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# Default to a complete build. Only an explicit -program can write hardware.
defaults=(-target_stage synth)
for arg in "$@"; do
    case "$arg" in
        -target_stage|-bit|-program) defaults=(); break ;;
    esac
done

exec vivado -mode batch -source "$script_dir/run_flow.tcl" -tclargs "${defaults[@]}" "$@"
