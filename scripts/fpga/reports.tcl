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

proc ensure_reports {config stage record} {
    set dir [file join [dict get $config output_dir] reports $stage]
    set script [file_hashes [list [file join [dict get $config repo_root] scripts fpga reports.tcl]]]
    set names {utilization hierarchical_utilization clocks high_fanout_nets methodology control_sets
               ram_utilization timing_summary critical_paths}
    if {$stage eq "impl"} {
        lappend names route_status hold_paths drc clock_interaction cdc
    }
    set refresh [expr {![dict exists $record reports] || [dict get $record reports] ne $script}]
    foreach name $names {
        set path [file join $dir $name.rpt]
        if {![file isfile $path] || ![file size $path]} {set refresh 1}
    }
    if {$refresh} {
        puts "FPGA $stage: writing reports"
        open_run [dict get $config $stage run_name]
        write_${stage}_reports $dir
    }
    return $script
}
