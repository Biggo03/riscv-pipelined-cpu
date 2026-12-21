# vivado -mode batch -source scripts/fpga/run_flow.tcl -tclargs -o DIR
source [file join [file dirname [info script]] resolve_config.tcl]

# Command-line paths are relative to the caller's working directory.
if {[llength $argv] > 0} {
    if {[llength $argv] != 2 || [lindex $argv 0] ne "-o"} {
        error "Usage: run_flow.tcl ?-o DIR?"
    }
    dict set fpga_config output_dir [resolve_output_dir [pwd] [lindex $argv 1]]
}

set output_dir [dict get $fpga_config output_dir]
file mkdir $output_dir
puts "FPGA output directory: $output_dir"

source [file join $fpga_script_dir setup_project.tcl]
setup_project $fpga_config

source [file join $fpga_script_dir generate_ip.tcl]
generate_ip $fpga_config
