# Generate IP after setup_project has created the Vivado project.
proc generate_ip {config} {
    generate_clock_wizard $config
    update_compile_order -fileset sources_1
}

proc generate_clock_wizard {config} {
    # Match the instance and port names in rtl/fpga/fpga_clk_gen.sv.
    set module_name clk_wiz_0
    if {![llength [get_ips -quiet $module_name]]} {
        create_ip -name clk_wiz -vendor xilinx.com -library ip -version 6.0 \
            -module_name $module_name
    } else {
        reset_target all [get_ips $module_name]
    }
    set ip [get_ips $module_name]

    # FDBK_AUTO selects automatic on-chip feedback.
    set_property -dict [list \
        CONFIG.PRIMITIVE                  MMCM \
        CONFIG.PRIM_SOURCE                Global_buffer \
        CONFIG.PRIM_IN_FREQ               [dict get $config ref_clk_freq_mhz] \
        CONFIG.PRIMARY_PORT               clk_in1 \
        CONFIG.NUM_OUT_CLKS               1 \
        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ [dict get $config sys_clk_freq_mhz] \
        CONFIG.CLK_OUT1_PORT              clk_out1 \
        CONFIG.FEEDBACK_SOURCE            FDBK_AUTO \
        CONFIG.USE_RESET                  true \
        CONFIG.RESET_TYPE                 ACTIVE_HIGH \
        CONFIG.RESET_PORT                 reset \
        CONFIG.USE_LOCKED                 true \
        CONFIG.LOCKED_PORT                locked \
        CONFIG.USE_DYN_RECONFIG           false \
    ] $ip

    generate_target all $ip
}
