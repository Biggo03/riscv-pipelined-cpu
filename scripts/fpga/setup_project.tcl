# Collect source files recursively in a stable order.
proc fpga_source_files {dir patterns} {
    set files [glob -nocomplain -types f -directory $dir {*}$patterns]
    foreach subdir [glob -nocomplain -types d -directory $dir *] {
        lappend files {*}[fpga_source_files $subdir $patterns]
    }
    return [lsort $files]
}

proc project_sources {config} {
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

    return [dict create sources_1 $rtl_files constrs_1 $constraints include_dir $include_dir]
}

proc setup_project {config {files {}}} {
    if {$files eq ""} {set files [project_sources $config]}
    set dir [file join [dict get $config output_dir] project]
    create_project -force riscv $dir -part [dict get $config part]
    sync_project_sources $config $files
}

# Synchronize only direct RTL and XDC sources. Vivado owns the generated IP files.
proc sync_project_sources {config files} {
    foreach set_name {sources_1 constrs_1} {
        set existing {}
        foreach obj [get_files -quiet -norecurse -of_objects [get_filesets $set_name]] {
            set path [get_property NAME $obj]
            if {[file extension $path] in {.sv .v .xdc}} {
                lappend existing $path
            }
        }
        set wanted [dict get $files $set_name]
        foreach path $existing {
            if {$path ni $wanted} {
                remove_files -fileset $set_name [list $path]
            }
        }
        set added {}
        foreach path $wanted {
            if {$path ni $existing} {
                lappend added $path
            }
        }
        if {[llength $added]} {
            add_files -fileset $set_name $added
        }
    }

    set sources [get_filesets sources_1]
    set_property include_dirs [list [dict get $files include_dir]] $sources
    set_property verilog_define [dict get $config verilog_define] $sources
    set_property top [dict get $config top_module] $sources
    update_compile_order -fileset sources_1
}
