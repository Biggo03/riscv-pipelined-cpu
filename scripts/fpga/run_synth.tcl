proc run_synth {config} {
    set name [dict get $config synth run_name]

    # Use the installed Vivado version's default synthesis flow and strategy.
    set existing [get_runs -quiet $name]
    if {[llength $existing]} {
        reset_run $existing
    } else {
        set default_run [get_runs synth_1]
        create_run $name -flow [get_property FLOW $default_run] \
            -strategy [get_property STRATEGY $default_run] -constrset constrs_1
    }
    current_run -synthesis [get_runs $name]
    launch_runs $name
    wait_on_run $name

    set status [get_property STATUS [get_runs $name]]
    if {![string match "synth_design Complete*" $status]} {
        error "Synthesis run '$name' failed with status '$status'"
    }
}

proc write_synth_reports {dir} {
    write_design_reports $dir
    report_timing_summary       -file [file join $dir timing_summary.rpt]
    report_timing -max_paths 10 -file [file join $dir critical_paths.rpt]
}
