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

proc run_ascon_dc {project_dir} {
    set top_module [env_or_default TOP_MODULE ascon]
    if {$top_module ni {ascon ascon_aead128}} {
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
    set output_dir [file join $project_dir syn]
    set work_dir [file join $source_dir work $run_name]
    set log_dir [file join $output_dir log $run_name]
    set mapped_dir [file join $output_dir mapped $run_name]
    set netlist_dir [file join $output_dir netlist $run_name]
    foreach path [list $work_dir $log_dir $mapped_dir $netlist_dir] {
        file mkdir $path
    }

    set_app_var search_path [concat [list . $source_dir] [get_app_var search_path]]
    set_app_var target_library [list $target_db]
    set_app_var link_library [list * $target_db]
    set_app_var hdlin_check_no_latch true
    set_app_var compile_seqmap_propagate_constants true
    set_app_var compile_enable_register_merging true
    define_design_lib WORK -path $work_dir
    set_svf [file join $mapped_dir ${top_module}.svf]

    if {![analyze -format sverilog -library WORK [file join $source_dir includes.sv]]} {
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

    source [file join $output_dir script ascon.sdc]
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
    foreach_in_collection cell [get_cells -hierarchical -filter "is_hierarchical == false"] {
        set area [get_attribute $cell area]
        set total_area [expr {$total_area + $area}]
        if {[get_attribute $cell is_sequential] eq "true"} {
            set seq_area [expr {$seq_area + $area}]
            incr seq_cells
        }
    }
    set leaf_cells [sizeof_collection [get_cells -hierarchical -filter "is_hierarchical == false"]]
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
    puts "\[DC\] PASS: $top_module"
}

set project_dir [file normalize [file join [file dirname [info script]] ../..]]
if {[catch {run_ascon_dc $project_dir} failure]} {
    puts stderr "\[DC\] FAIL: $failure"
    exit 1
}
exit 0
