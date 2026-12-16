# Mapeamento tecnológico de um dos topos públicos com Design Compiler.
# Usa o SDC canônico e as mesmas opções de compilação para os dois topos.
#
# Ambiente:
#   TOP_MODULE       ascon (padrão) ou ascon_aead128
#   TARGET_DB        biblioteca de células .db (obrigatória; fora do repositório)
#   ASCON_SYN_RUN    identificador da execução, prefixado pelo topo
#   CLOCK_PERIOD_NS  período alternativo para a varredura de frequência
# Use syn/run_dc.sh para isolar cada execução.

proc env_or_default {name default} {
    if {[info exists ::env($name)] && [string trim $::env($name)] ne ""} {
        return $::env($name)
    }
    return $default
}

proc write_status {path pairs} {
    set summary [open $path w]
    foreach {key value} $pairs {
        puts $summary "$key\t$value"
    }
    close $summary
}

proc qor_metric {report label} {
    set pattern [format {^\s*%s:\s+([0-9.]+)\s*$} $label]
    foreach line [split $report \n] {
        if {[regexp $pattern $line -> value]} {
            return $value
        }
    }
    error "Missing $label in report_qor"
}

proc run_ascon_dc {project_dir} {
    set top_module [env_or_default TOP_MODULE ascon]
    if {$top_module ni {ascon ascon_aead128 ascon_core}} {
        error "Unsupported TOP_MODULE: $top_module"
    }
    set target_db [env_or_default TARGET_DB ""]
    if {$target_db eq "" || ![file readable $target_db]} {
        error "TARGET_DB must name a readable .db library"
    }
    set run_name [env_or_default ASCON_SYN_RUN "${top_module}.dc.[clock seconds].[pid]"]
    if {![regexp {^[a-zA-Z0-9_.-]+$} $run_name] ||
        [string first "${top_module}." $run_name] != 0} {
        error "Invalid synthesis run name"
    }

    set source_dir [file join $project_dir src]
    set rtl_source [env_or_default DC_RTL_SOURCE active]
    set max_transition [env_or_default DC_MAX_TRANSITION_NS ""]
    set wire_load [env_or_default DC_WIRE_LOAD auto]
    set output_dir [file join $project_dir syn]
    set work_dir [file join $source_dir work $run_name]
    set log_dir [file join $output_dir log $run_name]
    set mapped_dir [file join $output_dir mapped $run_name]
    set netlist_dir [file join $output_dir netlist $run_name]
    foreach path [list $work_dir $log_dir $mapped_dir $netlist_dir] {
        file mkdir $path
    }

    set rtl_files [list [file join $source_dir includes.sv]]
    set include_dir $source_dir
    if {$rtl_source eq "frozen_v12"} {
        set filelist [open [file join $output_dir filelists ascon_frozen_v12.f] r]
        set rtl_files {}
        foreach entry [split [string trim [read $filelist]] \n] {
            lappend rtl_files [file join $project_dir $entry]
        }
        close $filelist
        set include_dir [file dirname [lindex $rtl_files 0]]
    } elseif {$rtl_source eq "rprimas_v4"} {
        set include_dir [file join $project_dir third_party ascon-verilog]
        set filelist [open [file join $include_dir file_list.txt] r]
        set unit [file join $work_dir rprimas_v4.sv]
        set handle [open $unit w]
        puts $handle "`define V4"
        foreach entry [split [string trim [read $filelist]] \n] {
            puts $handle "`include \"$entry\""
        }
        close $filelist
        close $handle
        set rtl_files [list $unit]
    }
    set_app_var search_path [concat [list . $include_dir] [get_app_var search_path]]
    set_app_var target_library [list $target_db]
    set_app_var link_library [list * $target_db]
    set_app_var hdlin_check_no_latch true
    set_app_var compile_seqmap_propagate_constants true
    set_app_var compile_enable_register_merging true
    define_design_lib WORK -path $work_dir
    set_svf [file join $mapped_dir ${top_module}.svf]

    if {![analyze -format sverilog -library WORK $rtl_files]} {
        error "RTL analysis failed"
    }
    if {![elaborate $top_module -library WORK]} {
        error "Elaboration failed for $top_module"
    }
    current_design $top_module
    if {![link]} {
        error "Link failed for $top_module"
    }
    redirect [file join $log_dir check_design_rtl.rpt] {check_design}

    if {$rtl_source eq "rprimas_v4"} {
        set clock_port clk
        set reset_port rst
    }
    source [file join $output_dir script ascon.sdc]
    if {$max_transition ne ""} {
        set_max_transition $max_transition [current_design]
    }
    if {$wire_load ne "auto"} {
        set_app_var auto_wire_load_selection false
        set_wire_load_mode top
        if {$wire_load eq "zero"} {
            # Suprimir a seleção automática ainda deixa o default da biblioteca.
            # Limpa esse atributo apenas na cópia em memória, sem escrever a .db.
            set libraries [get_libs [file rootname [file tail $target_db]]]
            if {[sizeof_collection $libraries] != 1} {
                error "Unable to locate the target library for zero wire load"
            }
            set_attribute $libraries default_wire_load ""
            remove_wire_load_model
        } elseif {![set_wire_load_model -name $wire_load]} {
            error "Unable to select wire load model $wire_load"
        }
    }
    set_fix_multiple_port_nets -all -buffer_constants
    redirect [file join $log_dir check_timing.rpt] {check_timing}

    # Hierarquia preservada para separar a área por módulo; sem clock gating
    # nem retiming, para que os dois topos sejam mapeados da mesma forma.
    if {![compile_ultra -no_autoungroup]} {
        error "compile_ultra failed for $top_module"
    }
    change_names -rules verilog -hierarchy

    redirect [file join $log_dir check_design.rpt] {check_design}
    redirect [file join $log_dir area.rpt] {report_area -hierarchy -nosplit}
    if {$wire_load ne "auto"} {
        redirect [file join $log_dir wire_load.rpt] {report_wire_load -nosplit}
    }
    if {$wire_load eq "zero"} {
        set handle [open [file join $log_dir area.rpt] r]
        set report [read $handle]
        close $handle
        if {![regexp {Net Interconnect area:\s+(undefined|0\.0+)(\s|$)} $report]} {
            error "Unexpected nonzero interconnect area with zero wire load"
        }
    }
    redirect [file join $log_dir qor.rpt] {report_qor}
    redirect [file join $log_dir timing.rpt] {
        report_timing -delay_type max -max_paths 10 -nosplit -input_pins -transition_time -capacitance
    }
    redirect [file join $log_dir timing_min.rpt] {report_timing -delay_type min -max_paths 5 -nosplit}
    redirect [file join $log_dir constraints.rpt] {report_constraint -all_violators -nosplit}
    redirect [file join $log_dir reference.rpt] {report_reference -hierarchy -nosplit}
    redirect [file join $log_dir cells.rpt] {report_cell -nosplit}
    redirect [file join $log_dir power_default.rpt] {report_power -hierarchy -nosplit}
    redirect [file join $log_dir units.rpt] {report_units}

    write -format ddc -hierarchy -output [file join $mapped_dir ${top_module}.ddc]
    write -format verilog -hierarchy -output [file join $netlist_dir ${top_module}_mapped.v]
    write_sdc [file join $mapped_dir ${top_module}_mapped.sdc]
    write_sdf -version 3.0 [file join $netlist_dir ${top_module}_mapped.sdf]
    set_svf -off

    set clock [get_clocks clock_i]
    set worst_path [get_timing_paths -delay_type max -max_paths 1]
    set wns [get_attribute $worst_path slack]
    set hold_path [get_timing_paths -delay_type min -max_paths 1]
    set whs [get_attribute $hold_path slack]
    set total_area 0.0
    set seq_area 0.0
    set seq_cells 0
    set cells [get_cells -hierarchical -filter "is_hierarchical == false"]
    set leaf_cells [sizeof_collection $cells]
    foreach_in_collection cell $cells {
        set area [get_attribute -quiet $cell area]
        if {$area eq ""} {
            # A coleção também pode conter objetos sem área de biblioteca,
            # ausentes na contagem de células físicas do report_qor.
            set handle [open [file join $log_dir qor.rpt] r]
            set report [read $handle]
            close $handle
            set total_area [qor_metric $report {Cell Area}]
            set seq_area [qor_metric $report {Noncombinational Area}]
            set seq_cells [qor_metric $report {Sequential Cell Count}]
            set leaf_cells [qor_metric $report {Leaf Cell Count}]
            break
        }
        set total_area [expr {$total_area + $area}]
        if {[get_attribute $cell is_sequential] eq "true"} {
            set seq_area [expr {$seq_area + $area}]
            incr seq_cells
        }
    }
    write_status [file join $log_dir status.tsv] [list \
        tool dc \
        top $top_module \
        mode mapped \
        library [file tail $target_db] \
        clock_period_ns [get_attribute $clock period] \
        wns_ns $wns \
        whs_ns $whs \
        cell_area $total_area \
        sequential_area $seq_area \
        leaf_cells $leaf_cells \
        sequential_cells $seq_cells]
    if {$rtl_source ne "active" || $wire_load ne "auto" || $max_transition ne ""} {
        set summary [open [file join $log_dir status.tsv] a]
        foreach {key value} [list rtl_source $rtl_source wire_load $wire_load max_transition_ns $max_transition] {
            puts $summary "$key\t$value"
        }
        close $summary
    }
    puts "\[DC\] PASS: $top_module"
}

set project_dir [file normalize [file join [file dirname [info script]] ../..]]
if {[catch {run_ascon_dc $project_dir} failure]} {
    puts stderr "\[DC\] FAIL: $failure"
    exit 1
}
exit 0
