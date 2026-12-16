#!/usr/bin/env bash
# Usa o produtor com AD antecipado da medição RTL também na GLS.
# GLS_CLOCK_PERIOD_NS seleciona 100 ns (padrão) ou 20 ns.
set -euo pipefail
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
case "${GLS_CLOCK_PERIOD_NS:-100}" in
  100) period_ns=100; half_period_ns=50 ;;
  20) period_ns=20; half_period_ns=10 ;;
  *) echo "GLS_CLOCK_PERIOD_NS deve ser 100 ou 20" >&2; exit 2 ;;
esac
mkdir -p "$project_dir/sim/work"
stage_dir="$(mktemp -d "$project_dir/sim/work/gls_common_sources.XXXXXX")"
echo "[GLS_COMMON] Sources: ${stage_dir#"$project_dir/"}"
mkdir -p "$stage_dir/sim/tb"
ln -s "$project_dir/syn" "$stage_dir/syn"
for name in lib tools work reference prepare_reference.sh test_vectors.sv; do
  ln -s "$project_dir/sim/$name" "$stage_dir/sim/$name"
done
for name in gls_ascon_aead128_tb.sv gls_saif_monitor.sv; do
  ln -s "$project_dir/sim/tb/$name" "$stage_dir/sim/tb/$name"
done

python3 - "$project_dir/sim" "$stage_dir/sim" "$period_ns" "$half_period_ns" <<'PY'
import re
import sys
from pathlib import Path

sim_dir, stage = map(Path, sys.argv[1:3])
period, half_period = sys.argv[3:]
testbenches = sim_dir / "tb"
rtl = (testbenches / "ascon_latency_tb.sv").read_text()
gate_level = (testbenches / "ascon_tb.sv").read_text()
gap = re.search(r"^  localparam int AD_EAGER_GAP = \d+;$", rtl, re.M)
driver = re.search(r"^  task automatic process_associated_block_eager\(.*?^  endtask$",
                   rtl, re.M | re.S)
if not gap or not driver:
    sys.exit("Não foi possível localizar o produtor de AD antecipado do teste RTL")

def replace_once(content, previous, replacement):
    if content.count(previous) != 1:
        sys.exit(f"Não foi possível substituir {previous!r} na cópia de trabalho")
    return content.replace(previous, replacement)

replacements = (
    ("  localparam time CLK_HALF_PERIOD = 50ns;", f"  localparam time CLK_HALF_PERIOD = {half_period}ns;"),
    ("  localparam int VECTOR_COUNT = 800;", f"  localparam int VECTOR_COUNT = 800;\n{gap[0]}"),
    ("  task automatic process_plaintext_block(", f"{driver[0]}\n\n  task automatic process_plaintext_block("),
    ("      process_associated_block(pack_block(test_vectors[vector_index].ad, byte_index));",
     "      process_associated_block_eager(\n"
     "          pack_block(test_vectors[vector_index].ad, byte_index),\n"
     "          byte_index + 8 >= test_vectors[vector_index].ad.size()\n"
     "      );"),
    ('    $display("[TB] ASCON CORE COMPLETED");',
     '    $display("[TB] ASCON CORE COMPLETED");\n    $display("[TB] AD_MODE: EAGER");'),
)
for previous, replacement in replacements:
    gate_level = replace_once(gate_level, previous, replacement)

(stage / "tb/ascon_tb.sv").write_text(gate_level)
runner = (sim_dir / "run_gls_vcs.sh").read_text()
runner = replace_once(runner, "\nperiod_ns=100.0\n", f"\nperiod_ns={period}.0\n")
runner = replace_once(runner, "\nhalf_period_ns=50\n", f"\nhalf_period_ns={half_period}\n")
(stage / "run_gls_vcs.sh").write_text(runner)
PY

# O fluxo existente confere a anotação SDF, os hashes e as janelas SAIF.
exec bash "$stage_dir/sim/run_gls_vcs.sh"
