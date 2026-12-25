# The manifest is a Tcl dictionary, never sourced as executable code.
proc read_manifest {path {override 0}} {
    if {[file isfile $path]} {
        set f [open $path r]
        try {
            set state [read $f]
        } finally {
            close $f
        }
        if {![catch {dict size [dict get $state config]}]} {
            return $state
        }
        if {!$override} {
            error "Invalid manifest '$path'. Use -override_config to initialize from a configuration file."
        }
        puts "Ignoring invalid build manifest"
    }
    return {}
}

proc save_manifest {path state} {
    set tmp "$path.tmp.[pid]"
    set f [open $tmp w]
    try {
        puts -nonewline $f $state
    } finally {
        close $f
    }
    file rename -force $tmp $path
}

# With -o, a saved build can be resumed even if its config file is gone.
proc load_build_config {options config_path root} {
    if {[dict exists $options -o]} {
        set dir [resolve_output_dir [pwd] [dict get $options -o]]
    } else {
        set from_file [read_fpga_config $config_path]
        set dir [resolve_output_dir $root [dict get $from_file output_dir]]
    }

    # The standard scratch build always follows the selected config file.
    set default_dir [file normalize [file join $root build fpga]]
    set override [expr {$dir eq $default_dir || [dict exists $options -override_config]}]
    set manifest [file join $dir build_manifest.tcl]
    set state [read_manifest $manifest $override]
    if {$override || ![dict size $state]} {
        if {![info exists from_file]} {
            set from_file [read_fpga_config $config_path]
        }
        set config $from_file
        puts "FPGA configuration from $config_path"
    } else {
        set config [dict get $state config]
        puts "Using saved FPGA configuration from $manifest"
    }

    # Save inputs only. Resolve paths and derived macros against the current tree.
    dict set config output_dir $dir
    set resolved [resolve_config $config $root]
    dict set state config $config
    return [list $resolved $state]
}

# Record the checkout at invocation time without affecting stage reuse.
proc get_git_info {root} {
    if {[catch {
        set commit [exec git -C $root rev-parse --verify HEAD]
        set branch [exec git -C $root branch --show-current]
        set status [exec git --no-optional-locks -C $root status --porcelain=v1 --untracked-files=normal]
    } msg]} {
        puts stderr "WARNING: Cannot read Git metadata: $msg"
        return [dict create commit unknown branch unknown dirty unknown]
    }
    if {$branch eq ""} {set branch HEAD}
    return [dict create commit $commit branch $branch dirty [expr {$status ne ""}]]
}

# Hash in batches to avoid starting a process for each source.
proc file_hashes {paths} {
    set hashes {}
    if {[llength $paths]} {
        set lines [split [exec sha256sum -- {*}$paths] "\n"]
        foreach path $paths line $lines {
            if {![regexp {^([0-9a-f]{64}) } $line -> digest]} {
                error "Cannot read SHA-256 digest for '$path'"
            }
            dict set hashes $path $digest
        }
    }
    return $hashes
}

proc build_inputs {config files} {
    set scripts [file join [dict get $config repo_root] scripts fpga]
    set inputs {}
    foreach {stage keys script} {
        project   {part repo_root}                  setup_project
        ip        {ref_clk_freq_mhz sys_clk_freq_mhz} generate_ip
        synth     {top_module verilog_define synth} run_synth
        impl      {impl}                            run_impl
        bitstream {}                                run_bitstream
    } {
        dict set inputs $stage script [file_hashes [list [file join $scripts $script.tcl]]]
        foreach key $keys {
            dict set inputs $stage $key [dict get $config $key]
        }
    }
    dict set inputs project vivado [version -short]
    dict set inputs project flow [file_hashes [list [file join $scripts run_flow.tcl] \
        [file join $scripts build_manifest.tcl] [file join $scripts resolve_config.tcl]]]
    set paths [concat [dict get $files sources_1] [dict get $files constrs_1] \
        [fpga_source_files [dict get $files include_dir] {*}]]
    foreach macro [dict get $config verilog_define] {
        if {[regexp {^(INSTR_HEX_FILE|MAIN_MEM_HEX|DATA_HEX_FILE)="(.+)"$} $macro -> key path]} {
            lappend paths $path
        }
    }
    dict set inputs synth files [file_hashes $paths]
    return $inputs
}

proc stage_change {state stage inputs} {
    if {![dict exists $state $stage inputs]} {return "no completed stage"}
    set previous [dict get $state $stage inputs]
    dict for {key value} $inputs {
        if {![dict exists $previous $key] || [dict get $previous $key] ne $value} {
            if {$key eq "files" && [dict exists $previous files]} {
                set old [dict get $previous files]
                dict for {path hash} $value {
                    if {![dict exists $old $path]} {return "added $path"}
                    if {[dict get $old $path] ne $hash} {return "changed $path"}
                }
                foreach path [dict keys $old] {
                    if {![dict exists $value $path]} {return "removed $path"}
                }
            }
            return "$key changed"
        }
    }
    if {$previous ne $inputs} {return "input set changed"}
    return ""
}

proc stage_output {config stage} {
    set out [dict get $config output_dir]
    set top [dict get $config top_module]
    set name [dict get $config impl run_name]
    switch $stage {
        project {return [file join $out project riscv.xpr]}
        ip {return [file join $out project riscv.srcs sources_1 ip clk_wiz_0 clk_wiz_0.xci]}
        bitstream {return [file join $out $name artifacts $top.bit]}
        synth - impl {
            set run [get_runs -quiet [dict get $config $stage run_name]]
            if {![llength $run]} {return ""}
            set suffix [expr {$stage eq "impl" ? "_routed" : ""}]
            return [file join [get_property DIRECTORY $run] $top$suffix.dcp]
        }
    }
}

proc output_change {config state stage} {
    set path [stage_output $config $stage]
    if {![file isfile $path] || ![file size $path]} {return "missing output $path"}
    if {$stage eq "project"} {
        # Later stages query the reopened project's IP and run objects.
        if {[catch {open_project $path} msg]} {
            error "Could not reopen '$path'. Use -force to rebuild. $msg"
        }
        if {[get_property PART [current_project]] ne [dict get $config part]} {
            close_project
            return "project part changed"
        }
        return ""
    }
    if {![dict exists $state $stage output] ||
        [dict get $state $stage output] ne [file_hashes [list $path]]} {
        return "output changed: $path"
    }
    if {$stage eq "ip"} {
        set ip [get_ips -quiet clk_wiz_0]
        if {![llength $ip] || [get_property IS_LOCKED $ip]} {return "IP missing or locked"}
        set gen [file join [dict get $config output_dir] project riscv.gen sources_1 ip clk_wiz_0]
        foreach file {clk_wiz_0.v clk_wiz_0_clk_wiz.v clk_wiz_0.xdc} {
            if {![file isfile [file join $gen $file]]} {return "missing $file"}
        }
    }
    if {$stage in {synth impl}} {
        set run [get_runs [dict get $config $stage run_name]]
        if {[get_property NEEDS_REFRESH $run]} {return "Vivado requires refresh"}
        set status [get_property STATUS $run]
        if {$stage eq "synth"} {
            if {![string match "synth_design Complete*" $status]} {return $status}
        } else {
            if {[get_property PARENT $run] ne [dict get $config synth run_name]} {
                return "synthesis parent changed"
            }
            if {![regexp {^(route_design|write_bitstream) Complete} $status]} {return $status}
        }
    }
    return ""
}

# Commit invalidation before touching the project, even for a partial build.
proc invalidate_from {manifest state stage reason} {
    puts "FPGA $stage: rebuilding ($reason)"
    set stages {project ip synth impl bitstream}
    foreach name [lrange $stages [lsearch -exact $stages $stage] end] {
        dict unset state $name
    }
    save_manifest $manifest $state
    return $state
}

proc build_fpga {config target force state} {
    set dir [dict get $config output_dir]
    puts "FPGA output directory: $dir"
    file mkdir $dir
    set manifest [file join $dir build_manifest.tcl]
    dict set state git [get_git_info [dict get $config repo_root]]
    save_manifest $manifest $state

    set files [project_sources $config]
    set inputs [build_inputs $config $files]
    set synced 0
    foreach stage {project ip synth impl bitstream} {
        set expected [dict get $inputs $stage]
        set reason [stage_change $state $stage $expected]
        if {$force && $stage eq "project"} {set reason "forced"}
        if {$reason eq ""} {set reason [output_change $config $state $stage]}
        if {$reason ne ""} {
            set state [invalidate_from $manifest $state $stage $reason]
            switch $stage {
                project {
                    setup_project $config $files
                    set synced 1
                }
                ip {generate_ip $config}
                synth {
                    if {!$synced} {sync_project_sources $config $files}
                    run_synth $config
                }
                impl {run_impl $config}
                bitstream {run_bitstream $config}
            }
            set path [stage_output $config $stage]
            if {![file isfile $path] || ![file size $path]} {
                error "Missing $stage output '$path'"
            }
            if {$stage eq "synth" && [build_inputs $config [project_sources $config]] ne $inputs} {
                error "Inputs changed during synthesis. Rerun the build."
            }
            dict set state $stage inputs $expected
            if {$stage ne "project"} {
                dict set state $stage output [file_hashes [list $path]]
            }
            save_manifest $manifest $state
        } else {
            puts "FPGA $stage: reusing existing output"
        }

        if {$stage in {synth impl}} {
            set reports [ensure_reports $config $stage [dict get $state $stage]]
            dict set state $stage reports $reports
            if {$stage eq "impl"} {
                set met [impl_timing_met [get_runs [dict get $config impl run_name]]]
                dict set state impl timing_met $met
                if {!$met} {dict unset state bitstream}
            }
            save_manifest $manifest $state
            if {$stage eq "impl" && !$met} {
                error "Implementation completed but timing failed. Stopping before bitstream generation."
            }
        }
        if {$stage eq $target} {break}
    }
    # Never hand off a bitstream if the source tree changed during a long build.
    if {$target eq "bitstream"} {
        if {[build_inputs $config [project_sources $config]] ne $inputs} {
            error "Build inputs changed during execution. Rerun before programming."
        }
        set path [stage_output $config bitstream]
        puts "FPGA bitstream: $path"
        return $path
    }
    return ""
}
