#!/usr/bin/env bash
# Latência (ciclos) e vazão em simulação RTL dos núcleos v1.2 (`ascon`) e
# Ascon-AEAD128 (`ascon_aead128`) com os mesmos comprimentos de AD/PT dos 800
# vetores legados, mais uma grade AEAD128 com AD,PT de 0 a 64 bytes. O v1.2 é
# medido também com AD antecipado (+EAGER_AD): blocos de AD apresentados em end_da.
# Cada etapa é uma chamada deste script em um novo bash, para que
# `set -e` interrompa a etapa no primeiro comando que falhar.
set -euo pipefail
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
script_path="$project_dir/sim/run_latency.sh"
reference_dir="$project_dir/sim/reference/ascon-c"

step_reference() {
  bash sim/prepare_reference.sh
  python3 sim/tools/latency_table.py pairs sim/test_vectors.sv "$work_dir/pairs_common.txt"
  python3 sim/tools/latency_table.py grid 64 "$work_dir/pairs_grid.txt"
  gcc -O2 -std=c99 -Wall -Wextra -Werror -DASCON_PRINT_STATE \
    -I"$reference_dir/crypto_aead/asconaead128/ref" -I"$reference_dir/tests" \
    sim/tools/latency_reference.c "$reference_dir/crypto_aead/asconaead128/ref/aead.c" \
    -o "$work_dir/latency_reference"
  "$work_dir/latency_reference" "$work_dir/pairs_common.txt" \
    "$work_dir/latency_aead128_stim.txt" "$work_dir/latency_aead128_expected.txt" \
    | tee "$work_dir/reference_common.log"
  grep -Fxq '[LAT_REFERENCE] CASES: 800' "$work_dir/reference_common.log"
  grep -Fxq '[LAT_REFERENCE] PASS' "$work_dir/reference_common.log"
  "$work_dir/latency_reference" "$work_dir/pairs_grid.txt" \
    "$work_dir/latency_grid_stim.txt" "$work_dir/latency_grid_expected.txt" \
    | tee "$work_dir/reference_grid.log"
  grep -Fxq '[LAT_REFERENCE] CASES: 4225' "$work_dir/reference_grid.log"
  grep -Fxq '[LAT_REFERENCE] PASS' "$work_dir/reference_grid.log"
}

step_v12() {
  vcs -full64 -sverilog -timescale=1ns/1ps -top ascon_latency_tb \
    +incdir+src +incdir+sim src/includes.sv sim/tb/ascon_latency_tb.sv \
    -Mdir="$work_dir/csrc_v12" -o "$work_dir/simv_v12" -l "$work_dir/compile_v12.log"
  (cd "$work_dir" && ./simv_v12 +OUT=latency_v12.txt -l simulation_v12.log)
  local log="$work_dir/simulation_v12.log"
  grep -Fxq '[LAT_V12] AD_MODE: LEGACY' "$log"
  grep -Fxq '[LAT_V12] CASES: 800' "$log"
  grep -Fxq '[LAT_V12] PASSED: 800' "$log"
  grep -Fxq '[LAT_V12] FAILED: 0' "$log"
  grep -Fxq '[LAT_V12] PROTOCOL_ERRORS: 0' "$log"
  grep -Fxq '[LAT_V12] PASS' "$log"
}

step_v12_eager() {
  # Reutiliza o executável da etapa v12; AD seguinte apresentado em end_da.
  (cd "$work_dir" && ./simv_v12 +EAGER_AD +OUT=latency_v12_eager.txt -l simulation_v12_eager.log)
  local log="$work_dir/simulation_v12_eager.log"
  grep -Fxq '[LAT_V12] AD_MODE: EAGER' "$log"
  grep -Fxq '[LAT_V12] CASES: 800' "$log"
  grep -Fxq '[LAT_V12] PASSED: 800' "$log"
  grep -Fxq '[LAT_V12] FAILED: 0' "$log"
  grep -Fxq '[LAT_V12] PROTOCOL_ERRORS: 0' "$log"
  grep -Fxq '[LAT_V12] PASS' "$log"
}

step_aead128() {
  vcs -full64 -sverilog -timescale=1ns/1ps -top ascon_aead128_latency_tb \
    +incdir+src src/includes.sv sim/tb/ascon_aead128_latency_tb.sv \
    -Mdir="$work_dir/csrc_aead128" -o "$work_dir/simv_aead128" \
    -l "$work_dir/compile_aead128.log"
  (cd "$work_dir" && ./simv_aead128 +STIM=latency_aead128_stim.txt +OUT=latency_aead128.txt \
    +ACTUAL=latency_aead128_actual.txt +LABEL=LAT_AEAD128 -l simulation_aead128.log)
  local log="$work_dir/simulation_aead128.log"
  grep -Fxq '[LAT_AEAD128] CASES: 800' "$log"
  grep -Fxq '[LAT_AEAD128] TAGS: 800' "$log"
  grep -Fxq '[LAT_AEAD128] TRANSFERS: 2512' "$log"
  grep -Fxq '[LAT_AEAD128] CIPHER_BLOCKS: 1312' "$log"
  grep -Fxq '[LAT_AEAD128] CONTRACT_ERRORS: 0' "$log"
  grep -Fxq '[LAT_AEAD128] GAP_ERRORS: 0' "$log"
  grep -Fxq '[LAT_AEAD128] PASS' "$log"
}

step_grid() {
  # Reutiliza o executável compilado na etapa aead128.
  (cd "$work_dir" && ./simv_aead128 +STIM=latency_grid_stim.txt +OUT=latency_grid.txt \
    +ACTUAL=latency_grid_actual.txt +LABEL=LAT_GRID -l simulation_grid.log)
  local log="$work_dir/simulation_grid.log"
  grep -Fxq '[LAT_GRID] CASES: 4225' "$log"
  grep -Fxq '[LAT_GRID] TAGS: 4225' "$log"
  grep -Fxq '[LAT_GRID] TRANSFERS: 20930' "$log"
  grep -Fxq '[LAT_GRID] CIPHER_BLOCKS: 10400' "$log"
  grep -Fxq '[LAT_GRID] CONTRACT_ERRORS: 0' "$log"
  grep -Fxq '[LAT_GRID] GAP_ERRORS: 0' "$log"
  grep -Fxq '[LAT_GRID] PASS' "$log"
}

step_table() {
  python3 sim/tools/latency_table.py table "$work_dir" | tee "$work_dir/latency_summary.txt"
  local summary="$work_dir/latency_summary.txt"
  grep -Fxq '[LAT] CASES: 800' "$summary"
  grep -Fxq '[LAT] GRID_CASES: 4225' "$summary"
  grep -Fxq '[LAT] MODEL_MISMATCHES: 0' "$summary"
  grep -Fxq '[LAT] PASS' "$summary"
  [[ -s "$work_dir/latency.csv" && -s "$work_dir/latency_grid.csv" ]]
}

if [[ "${1:-}" == "step" ]]; then
  work_dir="${SIM_RUN_DIR:?SIM_RUN_DIR ausente}"
  "step_$2"
  exit 0
fi

source "$project_dir/sim/lib/common.sh"
init_run latency
run_check reference bash "$script_path" step reference
run_check v12 bash "$script_path" step v12
run_check v12_eager bash "$script_path" step v12_eager
run_check aead128 bash "$script_path" step aead128
run_check grid bash "$script_path" step grid
run_check table bash "$script_path" step table
if (( failed_checks != 0 )); then
  exit 1
fi
cat "$work_dir/latency_summary.txt"
echo '[LATENCY] PASS: 800 pares comuns v1.2/AEAD128 e grade AEAD128 0..64 medidos e conferidos'
