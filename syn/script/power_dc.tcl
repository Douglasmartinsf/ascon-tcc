# Estimativa de potência de uma netlist mapeada pelo Design Compiler, com a
# atividade de chaveamento registrada em SAIF na simulação com netlist.
#
# Ambiente:
#   TOP_MODULE       ascon ou ascon_aead128
#   TARGET_DB        a mesma biblioteca .db usada no mapeamento
#   DC_RUN           execução DC de origem (<topo>.dc.<id>)
#   SAIF             arquivo SAIF da simulação com netlist
#   SAIF_INSTANCE    hierarquia do DUT dentro do SAIF (ex.: ascon_tb/dut)
#   POWER_RUN        identificador desta execução (<topo>.power.<id>)
#   CLOCK_PERIOD_NS  período usado na estimativa (padrão: o do SDC mapeado)

proc require_env {name} {
    if {![info exists ::env($name)] || [string trim $::env($name)] eq ""} {
        error "$name must be set"
    }
    return $::env($name)
}

proc run_ascon_power {project_dir} {
    set top_module [require_env TOP_MODULE]
    if {$top_module ni {ascon ascon_aead128}} {
        error "Unsupported TOP_MODULE: $top_module"
    }
    set target_db [require_env TARGET_DB]
    set dc_run [require_env DC_RUN]
    set saif [require_env SAIF]
    set saif_instance [require_env SAIF_INSTANCE]
    set power_run [require_env POWER_RUN]
    foreach {label value} [list DC_RUN $dc_run POWER_RUN $power_run] {
        if {![regexp {^[a-zA-Z0-9_.-]+$} $value] ||
            [string first "${top_module}." $value] != 0} {
            error "Invalid $label"
        }
    }
    set ddc [file join $project_dir syn mapped $dc_run ${top_module}.ddc]
    foreach path [list $target_db $ddc $saif] {
        if {![file readable $path]} {
            error "Unreadable input: $path"
        }
    }
    set log_dir [file join $project_dir syn log $power_run]
    file mkdir $log_dir

    set_app_var target_library [list $target_db]
    set_app_var link_library [list * $target_db]
    read_ddc $ddc
    current_design $top_module
    if {![link]} {
        error "Link failed for $top_module"
    }
    if {[info exists ::env(CLOCK_PERIOD_NS)] && $::env(CLOCK_PERIOD_NS) ne ""} {
        set period $::env(CLOCK_PERIOD_NS)
        if {![string is double -strict $period] || $period <= 0} {
            error "CLOCK_PERIOD_NS must be a positive number"
        }
        create_clock -name clock_i -period $period [get_ports clock_i]
    }

    reset_switching_activity
    if {![read_saif -input $saif -instance_name $saif_instance -auto_map_names -verbose]} {
        error "SAIF annotation failed"
    }
    redirect [file join $log_dir saif.rpt] {report_saif -hier -missing}
    redirect [file join $log_dir power.rpt] {report_power -analysis_effort high -nosplit}
    redirect [file join $log_dir power_hier.rpt] {report_power -hierarchy -analysis_effort high -nosplit}

    set summary [open [file join $log_dir status.tsv] w]
    puts $summary "tool\tdc"
    puts $summary "top\t$top_module"
    puts $summary "dc_run\t$dc_run"
    puts $summary "saif\t[file tail $saif]"
    puts $summary "saif_instance\t$saif_instance"
    puts $summary "clock_period_ns\t[get_attribute [get_clocks clock_i] period]"
    close $summary
    puts "\[POWER\] PASS: $top_module"
}

set project_dir [file normalize [file join [file dirname [info script]] ../..]]
if {[catch {run_ascon_power $project_dir} failure]} {
    puts stderr "\[POWER\] FAIL: $failure"
    exit 1
}
exit 0
