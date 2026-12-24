# Builds default to synth. Use -force to rebuild. Only -program writes hardware.
# vivado -mode batch -source scripts/fpga/run_flow.tcl -tclargs -target_stage impl -o DIR
# vivado -mode batch -source scripts/fpga/run_flow.tcl -tclargs -program
# vivado -mode batch -source scripts/fpga/run_flow.tcl -tclargs -program -bit FILE.bit
proc parse_flow_args {argv} {
    set options {}
    for {set i 0} {$i < [llength $argv]} {incr i} {
        set flag [lindex $argv $i]
        if {[dict exists $options $flag]} {
            error "Duplicate option '$flag'"
        }
        switch -- $flag {
            -force - -program { dict set options $flag 1 }
            -target_stage {
                set stage [lindex $argv [incr i]]
                if {$stage ni {synth impl bitstream}} {
                    error "-target_stage requires synth, impl, or bitstream"
                }
                dict set options $flag $stage
            }
            -o - -bit {
                set value [lindex $argv [incr i]]
                if {[string trim $value] eq "" || [string match -* $value]} {
                    error "Expected a path after $flag"
                }
                dict set options $flag $value
            }
            default { error "Unknown option '$flag'. Use -force, -target_stage STAGE, -program, -o DIR or -bit FILE.bit" }
        }
    }
    if {[dict exists $options -bit]} {
        if {![dict exists $options -program]} {
            error "-bit requires explicit -program"
        }
        if {[dict exists $options -force] || [dict exists $options -o] || [dict exists $options -target_stage]} {
            error "-force, -o and -target_stage cannot be used with an existing bitstream"
        }
    } elseif {[dict exists $options -program]} {
        if {[dict exists $options -target_stage] && [dict get $options -target_stage] ne "bitstream"} {
            error "-program requires a bitstream build or an existing -bit file"
        }
        dict set options -target_stage bitstream
    } elseif {![dict exists $options -target_stage]} {
        dict set options -target_stage synth
    }
    return $options
}

set fpga_script_dir [file dirname [file normalize [info script]]]
set flow_options [parse_flow_args $argv]
set program_requested [dict exists $flow_options -program]

if {[dict exists $flow_options -bit]} {
    source [file join $fpga_script_dir config.tcl]
    set bitstream_path [dict get $flow_options -bit]
} else {
    source [file join $fpga_script_dir resolve_config.tcl]
    set target_stage [dict get $flow_options -target_stage]
    if {[dict exists $flow_options -o]} {
        dict set fpga_config output_dir [resolve_output_dir [pwd] [dict get $flow_options -o]]
    }

    set output_dir [dict get $fpga_config output_dir]
    file mkdir $output_dir
    puts "FPGA output directory: $output_dir"

    foreach script {setup_project generate_ip reports run_synth run_impl run_bitstream build_manifest} {
        source [file join $fpga_script_dir $script.tcl]
    }
    set bitstream_path [build_fpga $fpga_config $target_stage [dict exists $flow_options -force]]
}

if {$program_requested} {
    source [file join $fpga_script_dir program_device.tcl]
    set part [dict get $fpga_config part]
    set parts [get_parts -quiet $part]
    if {[llength $parts] != 1} {
        error "Expected one Vivado part matching '$part'"
    }
    program_device $bitstream_path [get_property DEVICE $parts]
}
