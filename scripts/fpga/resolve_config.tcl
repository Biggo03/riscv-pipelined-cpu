# Source a trusted configuration in local scope, independent of previous builds.
proc read_fpga_config {path} {
    if {![file isfile $path] || ![file readable $path]} {
        error "Cannot read FPGA configuration '$path'"
    }
    source $path
    if {![info exists fpga_config] || [catch {dict size $fpga_config}]} {
        error "'$path' must define the fpga_config dictionary"
    }
    return $fpga_config
}

# The optional list uses Vivado syntax, e.g. {DEBUG MEM_DATA_W=128}.
proc resolve_config {config repo_root {macros {}}} {
    validate_fpga_config $config
    dict set config output_dir [resolve_output_dir $repo_root [dict get $config output_dir]]
    set overrides [index_macros $macros]
    set i_cache [dict get $config i_cache]
    if {[dict exists $overrides NO_ICACHE]} {
        if {[dict get $overrides NO_ICACHE] ne "NO_ICACHE"} {
            error "Use bare NO_ICACHE to disable the instruction cache"
        }
        set i_cache 0
    }

    set width ""
    if {$i_cache} {
        set width [resolve_mem_data_width $repo_root $overrides]
    }
    set images [resolve_program_images $repo_root [dict get $config test_program] $width]
    set overrides [resolve_image_overrides $repo_root $overrides $width]
    set defaults [build_verilog_defines $images]

    dict set config i_cache $i_cache
    dict set config repo_root $repo_root
    dict set config verilog_define [dict values [dict merge $defaults $overrides]]
    return $config
}

proc resolve_output_dir {base path} {
    if {[string trim $path] eq ""} {
        error "output_dir must not be empty"
    }
    set path [file normalize [file join $base $path]]
    if {[file exists $path] && ![file isdirectory $path]} {
        error "Output path is not a directory: $path"
    }
    return $path
}

# Keep each complete definition so flags, empty values and embedded '=' survive.
proc index_macros {macros} {
    set indexed {}
    foreach macro $macros {
        set name [lindex [split $macro =] 0]
        dict set indexed $name $macro
    }
    return $indexed
}

proc validate_fpga_config {config} {
    foreach stage {synth impl} {
        if {[string trim [dict get $config $stage run_name]] eq ""} {
            error "$stage run_name must not be empty"
        }
    }
    if {[dict get $config synth run_name] eq [dict get $config impl run_name]} {
        error "Synthesis and implementation run names must differ"
    }
    foreach key {top_module part test_program} {
        if {[string trim [dict get $config $key]] eq ""} {
            error "$key must not be empty"
        }
    }
    foreach key {ref_clk_freq_mhz sys_clk_freq_mhz} {
        set freq [dict get $config $key]
        if {![string is double -strict $freq] || !($freq > 0 && $freq < Inf)} {
            error "$key must be a positive frequency in MHz"
        }
    }
    if {![string is boolean -strict [dict get $config i_cache]]} {
        error "i_cache must be a boolean"
    }

    set program [dict get $config test_program]
    if {![regexp {^[A-Za-z0-9_.-]+$} $program] || $program in {. ..}} {
        error "Expected a test program name, got '$program'"
    }
}

proc find_program_dir {root program} {
    set matches [glob -nocomplain -types d -directory $root */$program]
    if {[llength $matches] == 0} {
        error "No program directory for '$program' under $root"
    }
    if {[llength $matches] > 1} {
        error "Ambiguous test program '$program' matches $matches"
    }

    return [lindex $matches 0]
}

proc resolve_mem_data_width {repo_root overrides} {
    if {[dict exists $overrides MEM_DATA_W]} {
        set macro [dict get $overrides MEM_DATA_W]
        if {![regexp {^MEM_DATA_W=(32|64|128|256|512)$} $macro -> width]} {
            error "MEM_DATA_W must be 32, 64, 128, 256, or 512 for cached builds"
        }
        return $width
    }

    set header [open [file join $repo_root common includes configuration_macros.sv] r]
    set macros [read $header]
    close $header
    if {![regexp -line {^\s*`define\s+MEM_DATA_W\s+([0-9]+)\M} $macros -> width]} {
        error "Cannot resolve MEM_DATA_W from configuration_macros.sv"
    }
    return $width
}

proc resolve_program_images {repo_root program width} {
    set root [file join $repo_root test_inputs compiled_programs]
    set program_dir [find_program_dir $root $program]
    set base [file join $program_dir $program]
    set instr_file $base.text.hex
    # Some checked-in assembly tests only supply the original .hex image.
    if {![file isfile $instr_file] && [file isfile $base.hex]} {
        set instr_file $base.hex
    }
    if {![file isfile $instr_file]} {
        error "Missing $instr_file. Run make -C $root"
    }
    set images [dict create instr $instr_file]
    if {[file isfile $base.data.hex]} {
        dict set images data $base.data.hex
    } elseif {[file tail [file dirname $program_dir]] ne "basic_asm_tests"} {
        error "Missing $base.data.hex. Run make -C $root"
    }

    if {$width ne ""} {
        set main_file $base.main_mem.$width.hex
        if {![file isfile $main_file]} {
            error "Missing $main_file. Run make -C $root MEM_DATA_WIDTHS=$width"
        }
        dict set images main_mem $main_file
    }
    return $images
}

# Validate replacements separately so an override cannot hide a missing image.
proc resolve_image_overrides {repo_root overrides width} {
    foreach name {INSTR_HEX_FILE DATA_HEX_FILE MAIN_MEM_HEX} {
        if {![dict exists $overrides $name]} {
            continue
        }
        set macro [dict get $overrides $name]
        set path [string range $macro [expr {[string length $name] + 1}] end]
        if {[string match {"*"} $path]} {
            set path [string range $path 1 end-1]
        }
        set path [file normalize [file join $repo_root $path]]
        if {![file isfile $path]} {
            error "$name must name an existing file, got '$macro'"
        }
        if {$name eq "MAIN_MEM_HEX" && $width ne "" &&
            [regexp {\.main_mem\.([0-9]+)\.hex$} $path -> bits] && $bits ne $width} {
            error "$name image '$path' does not match MEM_DATA_W=$width"
        }
        dict set overrides $name $name=\"$path\"
    }
    return $overrides
}

proc build_verilog_defines {images} {
    set defines [list INSTR_HEX_FILE=\"[dict get $images instr]\"]
    if {[dict exists $images data]} {
        lappend defines DATA_HEX_FILE=\"[dict get $images data]\"
    }
    if {[dict exists $images main_mem]} {
        lappend defines MAIN_MEM_HEX=\"[dict get $images main_mem]\"
    } else {
        lappend defines NO_ICACHE
    }
    return [index_macros $defines]
}
