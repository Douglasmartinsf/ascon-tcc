#!/usr/bin/env bash
# Simulação com netlist mapeada (GLS) e anotação SDF dos dois topos, a 100 ns,
# com registro de atividade (SAIF) na janela das operações para a análise de
# potência. Os testbenches funcionais existentes não são alterados.
#
# Ambiente:
#   DC_RUN_ASCON    execução DC do ascon (ex.: ascon.dc.NPMyt8)
#   DC_RUN_AEAD128  execução DC do ascon_aead128 (ex.: ascon_aead128.dc.Z6bre3)
#   CELL_VERILOG    modelos Verilog das células da biblioteca (com specify)
#   GLS_TOPS        subconjunto opcional: "ascon", "ascon_aead128" ou ambos
# Saída: sim/work/gls.XXXXXX/<topo>/ (compile.log, simulation.log, <topo>.saif
# e gls.tsv com DC_RUN, hashes da netlist, do SDF e do SAIF, instância,
# período e janela) e status.tsv da suíte. O SAIF cobre só as janelas ativas
# das operações (aceitação do init até end_tag_o), iguais nos dois topos.
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$project_dir/sim/lib/common.sh"
source "$project_dir/syn/lib/dc_run.sh"

if [[ -z "${CELL_VERILOG:-}" || ! -r "$CELL_VERILOG" ]]; then
  echo "CELL_VERILOG must name the readable cell Verilog models" >&2
  exit 2
fi
cell_verilog="$(cd "$(dirname "$CELL_VERILOG")" && pwd)/$(basename "$CELL_VERILOG")"
gls_tops="${GLS_TOPS:-ascon ascon_aead128}"
# Período fixo dos testbenches (CLK_HALF_PERIOD=50 em ascon_tb e no
# testbench AEAD128); registrado em gls.tsv para a análise de potência.
period_ns=100.0
half_period_ns=50

# Valida a execução DC de um topo antes de qualquer chamada ao VCS e devolve o
# diretório da netlist. A síntese precisa ter o mesmo período do relógio dos
# testbenches, e a netlist e o SDF precisam ter os hashes registrados pelo
# run_dc.sh; assim uma netlist de 20 ns ou um arquivo alterado é recusado na
# entrada.
netlist_dir() {
  local top="$1" dc_run="$2"
  require_dc_run "$project_dir" "$top" "$dc_run" "$period_ns" netlist sdf || {
    echo "DC run for $top must be an approved $period_ns ns run with intact netlist and SDF: '$dc_run'" >&2
    exit 2
  }
  echo "$project_dir/syn/netlist/$dc_run"
}

for top in $gls_tops; do
  case "$top" in
    ascon) ascon_netlist_dir="$(netlist_dir ascon "${DC_RUN_ASCON:-}")" ;;
    ascon_aead128) aead128_netlist_dir="$(netlist_dir ascon_aead128 "${DC_RUN_AEAD128:-}")" ;;
    *) echo "Unsupported GLS top: $top" >&2; exit 2 ;;
  esac
done

# Compila netlist + células + testbench + monitor SAIF e simula em out_dir.
# Argumentos: topo, diretório da netlist, topo do testbench, instância do DUT,
# defines extras (ex.: +define+GLS_HAS_INIT_READY ou ""), número de operações
# e arquivos de testbench.
simulate_netlist() {
  local top="$1" netlist="$2" tb_top="$3" dut="$4" extra_define="$5" operations="$6"
  shift 6
  local out_dir="$run_dir/$top"
  mkdir -p "$out_dir"
  vcs -full64 -sverilog -timescale=1ns/1ps \
    -top "$tb_top" -top gls_saif_monitor \
    "+define+CLK_HALF_PERIOD=$half_period_ns" \
    "+define+GLS_DUT=$dut" \
    "+define+GLS_DUT_NAME=\"$dut\"" \
    "+define+GLS_SDF=\"$netlist/${top}_mapped.sdf\"" \
    "+define+GLS_SAIF=\"$top.saif\"" \
    ${extra_define:+"$extra_define"} \
    "+define+GLS_OPERATIONS=$operations" \
    "+define+GLS_PERIOD_NS=$period_ns" \
    +incdir+sim \
    "$netlist/${top}_mapped.v" \
    -v "$cell_verilog" \
    "$@" sim/tb/gls_saif_monitor.sv \
    -Mdir="$out_dir/csrc" -o "$out_dir/simv" -l "$out_dir/compile.log"
  (cd "$out_dir" && ./simv -l simulation.log)
}

# Condições comuns aos dois topos: janela fechada, SAIF gerado, SDF anotado
# sem erros e nenhuma violação de timing check.
check_gls_window() {
  local top="$1" dut="$2" operations="$3" out_dir="$run_dir/$1"
  local log="$out_dir/simulation.log" violations
  grep -Fxq "[GLS] OPERATIONS: $operations" "$log"
  grep -Fxq "[GLS] SAIF_INSTANCE: $dut" "$log"
  grep -Eq '^\[GLS\] WINDOW_NS: [0-9]+\.[0-9]{3}$' "$log"
  [[ -s "$out_dir/$top.saif" ]]
  # O VCS processa o SDF na compilação. Só se aceita o aviso SDFCOM_NNTC
  # (hold/recovery negativos substituídos por 0, o que torna as checagens
  # mais restritivas); qualquer outro problema de SDF reprova o topo.
  grep -Fq 'Doing SDF annotation ...... Done' "$log"
  if grep -E '(Error|Warning)-\[SDF' "$out_dir/compile.log" "$log" | grep -vq 'SDFCOM_NNTC'; then
    echo "[GLS] unexpected SDF annotation messages for $top" >&2
    return 1
  fi
  if grep -Eq '^Error-' "$out_dir/compile.log" "$log"; then
    echo "[GLS] errors in VCS logs for $top" >&2
    return 1
  fi
  violations="$(grep -c 'Timing violation' "$log" || true)"
  echo "[GLS] TIMING_VIOLATIONS: $violations"
  [[ "$violations" == 0 ]]
  write_gls_metadata "$top" "$dut" "$operations" "$violations"
}

# Registra a identidade da atividade medida, para que a potência e a energia
# só combinem SAIF, netlist e período da mesma execução. Exige que a DURATION
# do SAIF (unidade de TIMESCALE) seja igual à soma das janelas do monitor.
write_gls_metadata() {
  local top="$1" dut="$2" operations="$3" violations="$4"
  local out_dir="$run_dir/$top" log="$run_dir/$top/simulation.log" dc_run netlist
  case "$top" in
    ascon) dc_run="$DC_RUN_ASCON"; netlist="$ascon_netlist_dir" ;;
    ascon_aead128) dc_run="$DC_RUN_AEAD128"; netlist="$aead128_netlist_dir" ;;
  esac
  python3 - "$out_dir/$top.saif" "$log" > "$out_dir/saif_check.tsv" <<'PY'
import re
import sys

saif = open(sys.argv[1]).read(4096)
log = open(sys.argv[2]).read()
scale = re.search(r"\(TIMESCALE\s+([0-9.]+)\s*(fs|ps|ns|us|ms|s)\)", saif)
duration = re.search(r"\(DURATION\s+([0-9.eE+-]+)\)", saif)
window = re.search(r"^\[GLS\] WINDOW_NS: ([0-9.]+)$", log, re.M)
if not (scale and duration and window):
    sys.exit("SAIF TIMESCALE/DURATION or WINDOW_NS missing")
unit = {"fs": 1e-6, "ps": 1e-3, "ns": 1.0, "us": 1e3, "ms": 1e6, "s": 1e9}[scale.group(2)]
duration_ns = float(duration.group(1)) * float(scale.group(1)) * unit
window_ns = float(window.group(1))
if abs(duration_ns - window_ns) > 0.01:
    sys.exit(f"SAIF DURATION {duration_ns} ns differs from WINDOW_NS {window_ns} ns")
print(f"saif_duration_ns\t{duration_ns:.3f}")
print(f"window_ns\t{window_ns:.3f}")
PY
  {
    printf 'top\t%s\n' "$top"
    printf 'dc_run\t%s\n' "$dc_run"
    printf 'netlist_sha256\t%s\n' "$(sha256sum "$netlist/${top}_mapped.v" | cut -d' ' -f1)"
    printf 'sdf_sha256\t%s\n' "$(sha256sum "$netlist/${top}_mapped.sdf" | cut -d' ' -f1)"
    printf 'saif\t%s\n' "$top.saif"
    printf 'saif_sha256\t%s\n' "$(sha256sum "$out_dir/$top.saif" | cut -d' ' -f1)"
    printf 'saif_instance\t%s\n' "${dut//./\/}"
    printf 'clock_period_ns\t%s\n' "$period_ns"
    printf 'operations\t%s\n' "$operations"
    printf 'timing_violations\t%s\n' "$violations"
    cat "$out_dir/saif_check.tsv"
  } > "$out_dir/gls.tsv"
}

gls_ascon() {
  # O legado não tem init_ready: init_i só pulsa com a FSM ociosa.
  simulate_netlist ascon "$ascon_netlist_dir" ascon_tb ascon_tb.dut \
    "" 800 sim/tb/ascon_tb.sv
  local log="$run_dir/ascon/simulation.log"
  grep -Fxq '[TB] TESTS EXECUTED: 800' "$log"
  grep -Fxq '[TB] TESTS PASSED:   800' "$log"
  grep -Fxq '[TB] TESTS FAILED:   0' "$log"
  check_gls_window ascon ascon_tb.dut 800
}

gls_aead128() {
  local out_dir="$run_dir/ascon_aead128"
  local reference_dir="$project_dir/sim/reference/ascon-c"
  mkdir -p "$out_dir"
  python3 sim/tools/gls_vectors.py sim/test_vectors.sv "$out_dir/gls_vectors.txt"
  gcc -O2 -std=c99 -Wall -Wextra -Werror \
    -I"$reference_dir/crypto_aead/asconaead128/ref" -I"$reference_dir/tests" \
    sim/tools/gls_reference.c "$reference_dir/crypto_aead/asconaead128/ref/aead.c" \
    -o "$out_dir/gls_reference"
  "$out_dir/gls_reference" "$out_dir/gls_vectors.txt" "$out_dir/gls_aead128.txt" \
    | tee "$out_dir/reference.log"
  grep -Fxq '[GLS_REFERENCE] CASES: 800' "$out_dir/reference.log"
  grep -Fxq '[GLS_REFERENCE] AD_TRANSFERS: 1200' "$out_dir/reference.log"
  grep -Fxq '[GLS_REFERENCE] PT_TRANSFERS: 1312' "$out_dir/reference.log"
  grep -Fxq '[GLS_REFERENCE] CIPHER_BLOCKS: 1312' "$out_dir/reference.log"
  grep -Fxq '[GLS_REFERENCE] PASS' "$out_dir/reference.log"
  simulate_netlist ascon_aead128 "$aead128_netlist_dir" gls_ascon_aead128_tb \
    gls_ascon_aead128_tb.dut \
    +define+GLS_HAS_INIT_READY \
    800 sim/tb/gls_ascon_aead128_tb.sv
  local log="$out_dir/simulation.log"
  grep -Fxq '[GLS] CASES: 800' "$log"
  grep -Fxq '[GLS] INITS: 800' "$log"
  grep -Fxq '[GLS] TRANSFERS: 2512' "$log"
  grep -Fxq '[GLS] AD_ENDS: 800' "$log"
  grep -Fxq '[GLS] PT_ENDS: 800' "$log"
  grep -Fxq '[GLS] CIPHER_BLOCKS: 1312' "$log"
  grep -Fxq '[GLS] TAGS: 800' "$log"
  grep -Fxq '[GLS] FAILURES: 0' "$log"
  grep -Fxq '[GLS] PASS' "$log"
  check_gls_window ascon_aead128 gls_ascon_aead128_tb.dut 800
}

# Cada topo roda num processo filho (--check) para que set -e valha dentro da
# verificação; run_check registra o retorno sem interromper o outro topo.
if [[ "${1:-}" == --check ]]; then
  run_dir="${SIM_RUN_DIR:?}"
  cd "$project_dir"
  case "${2:-}" in
    ascon) gls_ascon ;;
    ascon_aead128) gls_aead128 ;;
    *) exit 2 ;;
  esac
  exit 0
fi

if [[ " $gls_tops " == *" ascon_aead128 "* ]]; then
  bash "$project_dir/sim/prepare_reference.sh"
fi
init_run gls
cd "$project_dir"
{
  printf 'cell_verilog_sha256\t%s\n' "$(sha256sum "$cell_verilog" | cut -d' ' -f1)"
  printf 'dc_run_ascon\t%s\n' "${DC_RUN_ASCON:--}"
  printf 'dc_run_aead128\t%s\n' "${DC_RUN_AEAD128:--}"
} > "$run_dir/inputs.tsv"

for top in $gls_tops; do
  run_check "gls_$top" bash "$project_dir/sim/run_gls_vcs.sh" --check "$top"
done
cat "$run_dir/status.tsv"
(( failed_checks == 0 ))
