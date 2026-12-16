"""Reúne potência, energia e vazão das execuções com a regra comum de envio."""
import argparse
import csv
from pathlib import Path

from collect_ppa import (
    GE_UM2,
    MIN_SAIF_ANNOTATION_PCT,
    ROOT,
    STEADY,
    TOPS,
    dc_scenario,
    die,
    parse_gls,
    parse_power,
    read_table,
    read_text,
    run_dir,
)


def collect(gls_ids, power_ids, latency):
    rows = []
    pt_bits = sum(8 * int(row["pt_bytes"]) for row in latency)
    for top, gls_id, power_id, latency_field in zip(
        TOPS, gls_ids, power_ids, ("v12e_total", "aead128_total"),
    ):
        gls_dir = run_dir("sim/work", gls_id)
        if top == "ascon" and "[TB] AD_MODE: EAGER" not in read_text(
            gls_dir / "ascon/simulation.log"
        ).splitlines():
            die(f"{gls_id}: o ascon deve enviar os blocos de AD antecipadamente")
        gls = parse_gls(gls_dir, top)
        dc = dc_scenario(gls["dc_run"], top, gls["clock_period_ns"])
        power = parse_power(run_dir("syn/log", power_id), top)
        if (gls["operations"], gls["passed"], gls["failed"], gls["timing_violations"]) != (
            len(latency), len(latency), 0, 0,
        ):
            die(f"{gls_id}: simulação da netlist de {top} reprovada")
        if any(gls[f"{kind}_sha256"] != dc["artifacts"][kind] for kind in ("netlist", "sdf")):
            die(f"{gls_id}: netlist ou SDF de {top} diverge da síntese")
        if (any(power[key] != gls[key] for key in (
                "dc_run", "saif_sha256", "saif_instance", "clock_period_ns"))
                or power["gls_run"] != gls_id
                or power["ddc_sha256"] != dc["artifacts"]["ddc"]
                or power["library_sha256"] != dc["library_sha256"]):
            die(f"{power_id}: potência de {top} diverge da biblioteca, SAIF ou netlist da GLS")
        if power["nets_annotated_pct"] < MIN_SAIF_ANNOTATION_PCT:
            die(f"{power_id}: cobertura de anotação de atividade insuficiente")

        total_cycles = sum(int(row[latency_field]) for row in latency)
        mean_rtl = total_cycles / len(latency)
        mean_window = gls["window_ns"] / gls["operations"]
        window_cycles = mean_window / dc["period_ns"]
        if not 0 <= window_cycles - mean_rtl < 1:
            die(f"{gls_id}: janela da netlist de {top} diverge da média de ciclos em RTL")

        bits, cycles = STEADY[top]
        frequency = dc["freq_mhz"]
        rows.append({
            "frequency_mhz": f"{frequency:.0f}",
            "top": top,
            "dc_run": dc["dc_run"],
            "gls_run": gls_id,
            "power_run": power_id,
            "operations": gls["operations"],
            "rtl_mean_cycles": f"{mean_rtl:.4f}",
            "gls_mean_periods": f"{window_cycles:.4f}",
            "gls_window_ns": f"{gls['window_ns']:.3f}",
            "steady_pt_mbps": f"{bits / cycles * frequency:.4f}",
            "mean_pt_mbps": f"{pt_bits / total_cycles * frequency:.4f}",
            "cell_area_um2": f"{dc['cell_area']:.4f}",
            "cell_area_kge": f"{dc['cell_area'] / (1000 * GE_UM2):.4f}",
            "dynamic_power_uw": f"{power['dynamic_uw']:.5f}",
            "leakage_power_uw": f"{power['leakage_uw']:.5f}",
            "total_power_uw": f"{power['total_uw']:.5f}",
            "leakage_pct": f"{100 * power['leakage_uw'] / power['total_uw']:.2f}",
            "energy_per_operation_pj": f"{power['total_uw'] * mean_window * 1e-3:.4f}",
            "dynamic_energy_per_operation_pj": f"{power['dynamic_uw'] * mean_window * 1e-3:.4f}",
            "energy_per_pt_bit_pj": f"{power['total_uw'] * gls['window_ns'] / pt_bits * 1e-3:.4f}",
            "saif_annotated_pct": f"{power['nets_annotated_pct']:.2f}",
            "saif_conflicts": power["saif_conflicts"],
            "setup_wns_ns": dc["wns_ns"],
            "transition_violations": dc["drc"]["max_transition_violations"],
            "capacitance_violations": dc["drc"]["max_capacitance_violations"],
        })
    if rows[0]["frequency_mhz"] != rows[1]["frequency_mhz"]:
        die("Os núcleos foram simulados em frequências diferentes")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--latency", required=True, help="ID da execução RTL de latência")
    parser.add_argument("--scenario", action="append", nargs=4, required=True,
                        metavar=("GLS_V12", "GLS_AEAD128", "POWER_V12", "POWER_AEAD128"))
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    latency_dir = run_dir("sim/work", args.latency)
    if "[LAT] PASS" not in read_text(latency_dir / "latency_summary.txt").splitlines():
        die(f"{args.latency}: execução RTL reprovada")
    latency = read_table(latency_dir / "latency.csv", ",")
    rows = [row for scenario in args.scenario
            for row in collect(scenario[:2], scenario[2:], latency)]
    with (ROOT / args.out).open("w", newline="", encoding="ascii") as out:
        writer = csv.DictWriter(out, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


if __name__ == "__main__":
    main()
