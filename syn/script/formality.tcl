# Equivalência formal entre o RTL e a netlist mapeada pelo Design Compiler.
# Referência: src/includes.sv (SystemVerilog), elaborado em TOP_MODULE.
# Implementação: syn/netlist/<DC_RUN>/<topo>_mapped.v, com as células de TARGET_DB.
# Guidance: syn/mapped/<DC_RUN>/<topo>.svf gerado pela mesma execução DC.
#
# Ambiente:
#   TOP_MODULE  ascon (padrão) ou ascon_aead128
#   TARGET_DB   mesma biblioteca .db usada pelo DC (obrigatória)
#   DC_RUN      execução DC verificada (ex.: ascon.dc.NPMyt8)
#   ASCON_FM_RUN identificador desta execução (definido por syn/run_fm.sh)
# Use syn/run_fm.sh para isolar cada execução.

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

# Total (última coluna) de uma linha do resumo de report_status.
proc status_total {text label} {
    foreach line [split $text "\n"] {
        set trimmed [string trim $line]
        if {[string first $label $trimmed] == 0} {
            return [lindex $trimmed end]
        }
    }
    return 0
}

proc run_ascon_fm {project_dir} {
    set top_module [env_or_default TOP_MODULE ascon]
    if {$top_module ni {ascon ascon_aead128}} {
        error "Unsupported TOP_MODULE: $top_module"
    }
    set target_db [env_or_default TARGET_DB ""]
    if {$target_db eq "" || ![file readable $target_db]} {
        error "TARGET_DB must name a readable .db library"
    }
    set dc_run [env_or_default DC_RUN ""]
    if {![regexp {^[a-zA-Z0-9_.-]+$} $dc_run] ||
        [string first "${top_module}.dc." $dc_run] != 0} {
        error "DC_RUN must name a $top_module DC run"
    }
    set run_name [env_or_default ASCON_FM_RUN "${top_module}.fm.[clock seconds].[pid]"]
    if {![regexp {^[a-zA-Z0-9_.-]+$} $run_name] ||
        [string first "${top_module}.fm." $run_name] != 0} {
        error "Invalid Formality run name"
    }

    set source_dir [file join $project_dir src]
    set log_dir [file join $project_dir syn log $run_name]
    set svf [file join $project_dir syn mapped $dc_run ${top_module}.svf]
    set netlist [file join $project_dir syn netlist $dc_run ${top_module}_mapped.v]
    foreach path [list $svf $netlist] {
        if {![file readable $path]} {
            error "Missing DC output: $path"
        }
    }
    file mkdir $log_dir

    # Alinha as suposições do Formality às do DC (constantes, X, SVF).
    set_app_var synopsys_auto_setup true
    set_svf $svf

    read_db -technology_library $target_db

    if {![read_sverilog -r -libname WORK -12 -vcs "+incdir+$source_dir" \
            [file join $source_dir includes.sv]]} {
        error "RTL read failed"
    }
    if {![set_top r:/WORK/$top_module]} {
        error "Reference elaboration failed for $top_module"
    }

    if {![read_verilog -i -libname WORK -netlist $netlist]} {
        error "Netlist read failed"
    }
    if {![set_top i:/WORK/$top_module]} {
        error "Implementation link failed for $top_module"
    }

    redirect [file join $log_dir setup_status.rpt] {report_setup_status}
    redirect [file join $log_dir svf_guidance.rpt] {report_guidance}

    match
    redirect [file join $log_dir unmatched_points.rpt] {report_unmatched_points}

    set verified [verify]
    redirect -variable status_text {report_status}
    set status_file [open [file join $log_dir verification_status.rpt] w]
    puts $status_file $status_text
    close $status_file
    redirect [file join $log_dir failing_points.rpt] {report_failing_points}
    redirect [file join $log_dir unverified_points.rpt] {report_unverified_points}
    redirect [file join $log_dir aborted_points.rpt] {report_aborted_points}
    redirect [file join $log_dir not_compared_points.rpt] {report_not_compared_points}
    redirect [file join $log_dir passing_points.rpt] {report_passing_points}

    set passing [status_total $status_text "Passing (equivalent)"]
    set failing [status_total $status_text "Failing (not equivalent)"]
    set unverified [status_total $status_text "Unverified"]
    set aborted [status_total $status_text "Aborted"]
    write_status [file join $log_dir status.tsv] [list \
        tool fm \
        top $top_module \
        dc_run $dc_run \
        library [file tail $target_db] \
        reference rtl:src/includes.sv \
        implementation netlist:[file tail $netlist] \
        verify [expr {$verified == 1 ? "succeeded" : "failed"}] \
        passing_points $passing \
        failing_points $failing \
        unverified_points $unverified \
        aborted_points $aborted]

    if {$verified != 1 || $failing != 0 || $unverified != 0 || $aborted != 0} {
        error "Verification did not succeed (passing=$passing failing=$failing unverified=$unverified aborted=$aborted)"
    }
    puts "\[FM\] PASS: $top_module"
}

set project_dir [file normalize [file join [file dirname [info script]] ../..]]
if {[catch {run_ascon_fm $project_dir} failure]} {
    puts stderr "\[FM\] FAIL: $failure"
    exit 1
}
exit 0
