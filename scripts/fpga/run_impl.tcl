proc run_impl {config} {
    set name [dict get $config impl run_name]
    set parent [dict get $config synth run_name]
    set existing [get_runs -quiet $name]
    if {[llength $existing] && [get_property PARENT $existing] ne $parent} {
        delete_runs $existing
        set existing {}
    }
    if {[llength $existing]} {
        reset_run $existing
    } else {
        set default_run [get_runs impl_1]
        create_run $name -parent_run $parent -flow [get_property FLOW $default_run] \
            -strategy [get_property STRATEGY $default_run] -constrset constrs_1
    }
    current_run -implementation [get_runs $name]
    launch_runs $name -to_step route_design
    wait_on_run $name

    set run [get_runs $name]
    set status [get_property STATUS $run]
    if {![string match "route_design Complete*" $status]} {
        error "Implementation run '$name' failed with status '$status'"
    }
}

proc write_impl_reports {dir} {
    write_design_reports $dir
    report_route_status                  -file [file join $dir route_status.rpt]
    report_timing_summary -check_timing_verbose -report_unconstrained \
        -file [file join $dir timing_summary.rpt]
    report_timing -delay_type max -max_paths 20 -file [file join $dir critical_paths.rpt]
    report_timing -delay_type min -max_paths 20 -file [file join $dir hold_paths.rpt]
    report_drc                           -file [file join $dir drc.rpt]
    report_clock_interaction             -file [file join $dir clock_interaction.rpt]
    report_cdc -details                  -file [file join $dir cdc.rpt]
}

proc impl_timing_met {run} {
    # Vivado exposes total negative pulse-width slack on the run.
    foreach metric {WNS WHS TPWS} {
        set slack [get_property STATS.$metric $run]
        if {![string is double -strict $slack]} {
            error "Missing post-route $metric for '$run'. Cannot confirm timing closure."
        }
        if {$slack < 0} {
            puts "Timing violation on $run: $metric = $slack ns"
            return 0
        }
    }
    return 1
}
