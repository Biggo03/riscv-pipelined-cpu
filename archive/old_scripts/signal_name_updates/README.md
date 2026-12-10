# Legacy signal-renaming utility

`signal_change.py` discovers `.sv` files recursively within the supplied RTL and
testbench roots. It rejects duplicate filenames and preserves each file's path
relative to its input root when writing to the corresponding output root. A
memory module therefore stays under `memory/` in the RTL output tree.

Use the Python functions `parse_directory(rtl_path, tb_path, csv_path)` and
`rename_apply(maps, rtl_out_path, tb_out_path)` with an explicit rename CSV and
separate temporary output directories; inspect the generated changes before
applying them.

This remains a legacy, line-oriented renamer, not a SystemVerilog parser. Its
suffix patterns target the old single-letter stages and are not a general
renamer for current `_if`, `_de`, `_ex`, `_mem`, and `_wb` conventions. The sample
`__main__` entry uses historical working-directory paths and a rename CSV not
shipped with this repository. It is not an automated migration command for the
current tree. No renaming is performed by the memory-directory reorganization.
