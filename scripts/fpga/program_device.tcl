# Program one FPGA on the local JTAG chain. The expected device is the
# silicon name (e.g. xc7z010), without the package or speed grade.
proc program_device {bitstream_path expected_device} {
    set path [file normalize $bitstream_path]
    if {![string equal -nocase [file extension $path] ".bit"] ||
        ![file isfile $path] || ![file readable $path] || [file size $path] == 0} {
        error "Expected a readable, nonempty .bit file, got '$bitstream_path'"
    }
    if {[string trim $expected_device] eq ""} {
        error "Expected FPGA device must not be empty"
    }

    open_hw_manager
    try {
        connect_hw_server -url localhost:3121
        set targets [get_hw_targets -quiet]
        if {[llength $targets] != 1} {
            error "Expected one local JTAG target, found [llength $targets] ($targets)"
        }
        current_hw_target [lindex $targets 0]
        open_hw_target
        set device [find_jtag_device $expected_device]
        current_hw_device $device
        set_property PROGRAM.FILE $path $device
        puts "Programming $device on [current_hw_target] with $path"
        program_hw_devices $device
        refresh_hw_device $device
        if {[get_property REGISTER.IR.BIT5_DONE $device] ne "1"} {
            error "Programming verification failed for '$device'. DONE is not asserted."
        }
        puts "Programmed $device successfully (DONE asserted)"
    } finally {
        close_hw_manager
    }
}

proc find_jtag_device {expected_device} {
    set devices [get_hw_devices -quiet]
    set matches {}
    foreach device $devices {
        # Hardware Manager appends the JTAG chain index, e.g. xc7z010_1.
        set part [regsub {_[0-9]+$} [get_property NAME $device] ""]
        if {[string equal -nocase $part $expected_device]} {
            lappend matches $device
        }
    }
    if {[llength $matches] != 1} {
        error "Expected one '$expected_device' on the JTAG chain, found [llength $matches] among ($devices)"
    }
    return [lindex $matches 0]
}
