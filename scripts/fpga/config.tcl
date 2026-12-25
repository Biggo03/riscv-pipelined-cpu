# FPGA build inputs. The board defaults target the Zybo Z7-10.
# Relative output_dir paths start at the repository root. Override with -o DIR.
set fpga_config [dict create \
    output_dir       build/fpga \
    top_module       fpga_top \
    part             xc7z010clg400-1 \
    ref_clk_freq_mhz 125.0 \
    sys_clk_freq_mhz 50.0 \
    test_program     full_test_one \
    i_cache          1 \
    synth            [dict create run_name riscv_synth] \
    impl             [dict create run_name riscv_impl] \
]
