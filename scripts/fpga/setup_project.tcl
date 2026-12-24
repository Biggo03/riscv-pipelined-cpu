# Collect source files recursively in a stable order.
proc fpga_source_files {dir patterns} {
    set files [glob -nocomplain -types f -directory $dir {*}$patterns]
    foreach subdir [glob -nocomplain -types d -directory $dir *] {
        lappend files {*}[fpga_source_files $subdir $patterns]
    }
    return [lsort $files]
}

proc setup_project {config} {
    set root [dict get $config repo_root]
    set rtl_dir [file join $root rtl]
    set constraints_dir [file join $root scripts fpga constraints]
    set include_dir [file join $root common includes]

    set rtl_files [fpga_source_files $rtl_dir {*.sv *.v}]
    set constraints [fpga_source_files $constraints_dir {*.xdc}]
    if {![llength $rtl_files]} {
        error "No RTL sources found in $rtl_dir"
    }
    if {![llength $constraints]} {
        error "No XDC constraints found in $constraints_dir"
    }
    if {![file isdirectory $include_dir]} {
        error "Missing RTL include directory $include_dir"
    }

    create_project riscv [file join [dict get $config output_dir] project] -part [dict get $config part]
    add_files -fileset sources_1 $rtl_files
    add_files -fileset constrs_1 $constraints

    set sources [get_filesets sources_1]
    set_property include_dirs [list $include_dir] $sources
    set_property verilog_define [dict get $config verilog_define] $sources
    set_property top [dict get $config top_module] $sources
    update_compile_order -fileset sources_1
}
