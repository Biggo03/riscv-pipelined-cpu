# Continue the routed implementation run and return the exported bitstream path.
proc run_bitstream {config} {
    set name [dict get $config impl run_name]
    set run [get_runs $name]
    set status [get_property STATUS $run]
    if {![regexp {^(route_design|write_bitstream) Complete} $status] || [get_property NEEDS_REFRESH $run]} {
        error "Bitstream generation requires a current routed run, got '$name' ($status)"
    }
    if {![impl_timing_met $run]} {
        error "Timing failed for '$name'. Bitstream generation blocked."
    }

    set filename [dict get $config top_module].bit
    set source [file join [get_property DIRECTORY $run] $filename]
    if {[string match "write_bitstream Complete*" $status]} {
        # Regenerate a lost or invalid artifact without rerouting.
        open_run $name
        write_bitstream -force $source
    } else {
        launch_runs $name -to_step write_bitstream
        wait_on_run $name
        set status [get_property STATUS $run]
        if {![string match "write_bitstream Complete*" $status]} {
            error "Bitstream generation failed for '$name' with status '$status'"
        }
    }
    set dir [file join [dict get $config output_dir] $name artifacts]
    return [export_bitstream $source $dir]
}

proc export_bitstream {source dir} {
    if {![file isfile $source] || [file size $source] == 0} {
        error "Missing or empty bitstream '$source'"
    }

    file mkdir $dir
    set artifact [file normalize [file join $dir [file tail $source]]]
    file copy -force $source $artifact
    if {![file isfile $artifact] || [file size $artifact] != [file size $source]} {
        error "Bitstream copy verification failed for '$artifact'"
    }
    return $artifact
}
