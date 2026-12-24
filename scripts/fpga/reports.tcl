proc write_design_reports {dir} {
    file mkdir $dir
    report_utilization               -file [file join $dir utilization.rpt]
    report_utilization -hierarchical -file [file join $dir hierarchical_utilization.rpt]
    report_clocks                    -file [file join $dir clocks.rpt]
    report_high_fanout_nets          -file [file join $dir high_fanout_nets.rpt]
    report_methodology               -file [file join $dir methodology.rpt]
    report_control_sets              -file [file join $dir control_sets.rpt]
    report_ram_utilization           -file [file join $dir ram_utilization.rpt]
}
