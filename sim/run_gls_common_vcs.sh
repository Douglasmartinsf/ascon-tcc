#!/usr/bin/env bash
# Usa o produtor com AD antecipado da medição RTL também na GLS.
# GLS_CLOCK_PERIOD_NS seleciona o período da síntese (padrão: 100 ns).
# GLS_STIMULUS=sdc aplica as entradas funcionais 1 ns após a subida.
set -euo pipefail
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$project_dir/sim/lib/reference_v12.sh"
period_ns="${GLS_CLOCK_PERIOD_NS:-100}"
if ! [[ "$period_ns" =~ ^[0-9]+(\.[0-9]{1,3})?$ ]] ||
   ! half_period_ns="$(awk -v period="$period_ns" 'BEGIN {
     ps = int(period * 1000 + 0.5)
     if (period <= 2 || ps % 2) exit 1
     printf "%.3f", period / 2
   }')"; then
  echo "GLS_CLOCK_PERIOD_NS deve ser maior que 2 ns e ter semiperíodo inteiro em ps" >&2
  exit 2
fi
period_ns="$(awk -v period="$period_ns" 'BEGIN { printf "%.3f", period }')"
mkdir -p "$project_dir/sim/work"
stage_dir="$(mktemp -d "$project_dir/sim/work/gls_common_sources.XXXXXX")"
echo "[GLS_COMMON] Sources: ${stage_dir#"$project_dir/"}"
mkdir -p "$stage_dir/sim/tb"
ln -s "$project_dir/syn" "$stage_dir/syn"
for name in lib tools work reference prepare_reference.sh; do
  ln -s "$project_dir/sim/$name" "$stage_dir/sim/$name"
done
case "${GLS_PROFILE:-short}" in
  short) ln -s "$project_dir/sim/test_vectors.sv" "$stage_dir/sim/test_vectors.sv" ;;
  da16_tc1024|da1024_tc1024)
    bash "$project_dir/sim/prepare_reference.sh"
    build_reference_v12 "$stage_dir/sim"
    python3 "$project_dir/sim/tools/latency_long.py" prepare-gls \
      "$project_dir" "$stage_dir/sim" "$GLS_PROFILE"
    ;;
  *) echo "GLS_PROFILE inválido" >&2; exit 2 ;;
esac
for name in gls_ascon_aead128_tb.sv gls_saif_monitor.sv; do
  ln -s "$project_dir/sim/tb/$name" "$stage_dir/sim/tb/$name"
done

python3 - "$project_dir/sim" "$stage_dir/sim" "$period_ns" "$half_period_ns" "${GLS_STIMULUS:-negedge}" <<'PY'
import re
import sys
from pathlib import Path

sim_dir, stage = map(Path, sys.argv[1:3])
period, half_period, stimulus = sys.argv[3:]
testbenches = sim_dir / "tb"
rtl = (testbenches / "ascon_latency_tb.sv").read_text()
long_profile = (stage / "ascon_tb.sv").is_file()
gate_level = (stage / "ascon_tb.sv" if long_profile else testbenches / "ascon_tb.sv").read_text()
gap = re.search(r"^  localparam int AD_EAGER_GAP = \d+;$", rtl, re.M)
driver = re.search(r"^  task automatic process_associated_block_eager\(.*?^  endtask$",
                   rtl, re.M | re.S)
if not gap or not driver:
    sys.exit("Não foi possível localizar o produtor de AD antecipado do teste RTL")

def replace_once(content, previous, replacement):
    if content.count(previous) != 1:
        sys.exit(f"Não foi possível substituir {previous!r} na cópia de trabalho")
    return content.replace(previous, replacement)

vector_count = 1 if long_profile else 800
count_line = f"  localparam int VECTOR_COUNT = {vector_count};"
replacements = (
    ("  localparam time CLK_HALF_PERIOD = 50ns;", f"  localparam realtime CLK_HALF_PERIOD = {half_period}ns;"),
    (count_line, f"{count_line}\n{gap[0]}"),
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

if stimulus == "sdc":
    drive = "next_drive();"
    for task in ("pulse_initialization", "process_associated_block_eager",
                 "process_plaintext_block", "finalize_and_read_outputs"):
        original = re.search(rf"^  task automatic {task}\(.*?^  endtask$", gate_level, re.M | re.S)[0]
        revised = original.replace("@(negedge clock_i);", drive)
        # A +1 ns, um pulso da operação anterior ainda pode estar alto
        # enquanto se retira valid. Aguarda a baixa antes da nova conclusão.
        if task == "process_associated_block_eager":
            revised = replace_once(revised,
                "    if (last_block) wait (end_associate_o === 1'b1);",
                "    if (last_block) begin\n"
                "      wait (end_associate_o === 1'b0);\n"
                "      wait (end_associate_o === 1'b1);\n"
                "    end")
        if task == "process_plaintext_block":
            revised = replace_once(revised, "    wait (end_cipher_o === 1'b1);",
                                   "    wait (end_cipher_o === 1'b0);\n    wait (end_cipher_o === 1'b1);")
        gate_level = replace_once(gate_level, original, revised)
    gate_level = replace_once(gate_level, "task automatic pulse_initialization();",
                              "task automatic pulse_initialization(input int vector_index);")
    key_nonce = ("    key_i   = test_vectors[vector_index].key;\n"
                 "    nonce_i = test_vectors[vector_index].nonce;\n")
    gate_level = replace_once(gate_level, key_nonce + "\n    pulse_initialization();",
                              "    pulse_initialization(vector_index);")
    gate_level = replace_once(gate_level, "    init_i = 1'b1;\n", key_nonce + "    init_i = 1'b1;\n")
    gate_level = replace_once(gate_level, "  task automatic reset_dut();\n    clear_controls();",
                              f"  task automatic reset_dut();\n    {drive}\n    clear_controls();")
    gate_level = replace_once(gate_level, "  task automatic reset_dut();", """  task automatic next_drive();
    @(posedge clock_i);
    #1ns;
  endtask

  int vector_cycles, last_completed;
  always @(posedge clock_i) begin
    if (tests_passed + tests_failed != last_completed) begin
      last_completed = tests_passed + tests_failed;
      vector_cycles = 0;
    end
    if (++vector_cycles > 4096) $fatal(1, "[TB] timeout no vetor %0d", last_completed);
  end
  final $display("[TB] OPERATIONS_OK: %0d", tests_passed);

  task automatic reset_dut();""")

(stage / "tb/ascon_tb.sv").write_text(gate_level)
runner = (sim_dir / "run_gls_vcs.sh").read_text()
runner = replace_once(runner, "\nperiod_ns=100.0\n", f"\nperiod_ns={period}\n")
runner = replace_once(runner, "\nhalf_period_ns=50\n", f"\nhalf_period_ns={half_period}\n")
(stage / "run_gls_vcs.sh").write_text(runner)
PY

# O fluxo existente confere a anotação SDF, os hashes e as janelas SAIF.
exec bash "$stage_dir/sim/run_gls_vcs.sh"
