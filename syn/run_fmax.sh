#!/usr/bin/env bash
# Busca o período de clock de TOP_MODULE pelo critério de setup (WNS >= 0).
# Cada ponto é uma execução completa de syn/run_dc.sh com CLOCK_PERIOD_NS; o
# fluxo de síntese não é duplicado aqui. O compile_ultra reotimiza a lógica a
# cada período e não é monotônico: um período menor pode fechar mesmo com um
# vizinho maior violado. Por isso o resultado publicado é o menor período
# MEDIDO com WNS >= 0 entre todos os pontos sintetizados, e não um mínimo
# garantido; a busca só escolhe onde amostrar, densamente perto da fronteira.
#
# Estratégia (rodadas de pontos sintetizados em paralelo):
#   0. Sobre-restrição: um ponto na metade do período estimado; o atraso
#      alcançado (período - WNS) estima o limite por baixo.
#   1. Grade grossa: FMAX_JOBS pontos a cada FMAX_STEP_NS a partir dessa
#      estimativa, subindo até algum atender e descendo enquanto todos
#      atenderem.
#   2. Grade fina: todos os períodos de 0,1 ns entre o maior violado e o menor
#      atendido, até não haver intervalo maior que a resolução.
# O status registra também as violações de regras de projeto do ponto escolhido.
#
# Ambiente:
#   TOP_MODULE        ascon (padrão) ou ascon_aead128
#   TARGET_DB         biblioteca .db (obrigatória; repassada a run_dc.sh)
#   DC_REFERENCE_RUN  execução DC aprovada (ex.: ascon.dc.NPMyt8); o período
#                     menos o WNS dela é a estimativa inicial
#   FMAX_ESTIMATE_NS  estimativa explícita; tem precedência sobre a referência
#   FMAX_JOBS         sínteses simultâneas por rodada (padrão 4)
#   FMAX_STEP_NS      passo da grade grossa (padrão 0,5)
#   FMAX_MAX_NS       teto da busca (padrão 100); é sempre medido antes de a
#                     busca declarar que nenhum período atende setup
# Resolução fixa de 0,1 ns. Saída em syn/log/<topo>.fmax.XXXXXX/.
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
top_module="${TOP_MODULE:-ascon}"
case "$top_module" in
  ascon|ascon_aead128) ;;
  ascon_core) [[ "${DC_RTL_SOURCE:-}" == rprimas_v4 ]] || exit 2 ;;
  *) echo "Unsupported TOP_MODULE: $top_module" >&2; exit 2 ;;
esac
if [[ -z "${TARGET_DB:-}" || ! -r "$TARGET_DB" ]]; then
  echo "TARGET_DB must name a readable .db library" >&2
  exit 2
fi
number_re='^[0-9]+([.][0-9]+)?$'
for name in FMAX_ESTIMATE_NS FMAX_STEP_NS FMAX_MAX_NS; do
  if [[ -n "${!name:-}" ]] && ! [[ "${!name}" =~ $number_re ]]; then
    echo "$name must be a positive number" >&2
    exit 2
  fi
done
jobs="${FMAX_JOBS:-4}"
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "FMAX_JOBS must be a positive integer" >&2; exit 2; }

mkdir -p "$project_dir/syn/log"
log_dir="$(mktemp -d "$project_dir/syn/log/${top_module}.fmax.XXXXXX")"
exec > >(tee "$log_dir/fmax.log") 2>&1
echo "[FMAX] Top: $top_module"
echo "[FMAX] Evidence: ${log_dir#"$project_dir/"}"

# Os períodos são tratados em décimos de ns (inteiros) para evitar
# arredondamento de ponto flutuante no Bash.
to_tenths_ceil() { awk -v v="$1" 'BEGIN { t = v * 10; i = int(t); if (t > i + 1e-9) i++; print i }'; }
to_ns() { printf '%d.%d' $(($1 / 10)) $(($1 % 10)); }
status_value() { awk -F'\t' -v k="$2" '$1 == k { print $2 }' "$1"; }

max_tenths="$(to_tenths_ceil "${FMAX_MAX_NS:-100}")"
step="$(to_tenths_ceil "${FMAX_STEP_NS:-0.5}")"
(( step >= 1 )) || step=1
if [[ -n "${FMAX_ESTIMATE_NS:-}" ]]; then
  estimate="$(to_tenths_ceil "$FMAX_ESTIMATE_NS")"
elif [[ -n "${DC_REFERENCE_RUN:-}" ]]; then
  reference_status="$project_dir/syn/log/$DC_REFERENCE_RUN/status.tsv"
  [[ "$DC_REFERENCE_RUN" == "$top_module".dc.* && -r "$reference_status" ]] || {
    echo "DC_REFERENCE_RUN must name an existing $top_module DC run" >&2
    exit 2
  }
  estimate="$(to_tenths_ceil "$(awk -v p="$(status_value "$reference_status" clock_period_ns)" \
    -v w="$(status_value "$reference_status" wns_ns)" 'BEGIN { print p - w }')")"
  echo "[FMAX] Estimate from $DC_REFERENCE_RUN: $(to_ns "$estimate") ns"
else
  echo "DC_REFERENCE_RUN or FMAX_ESTIMATE_NS is required" >&2
  exit 2
fi
(( estimate >= 2 && estimate <= max_tenths )) || estimate="$max_tenths"

printf 'period_ns\twns_ns\tcell_area\tresult\tdc_run\n' > "$log_dir/fmax.tsv"
declare -A point_run point_wns point_met

# Sintetiza uma lista de períodos (em décimos) em paralelo e registra cada um.
run_round() {
  local label="$1" tenths period output run status_file wns area result failed=0
  shift
  local -a pending=() pids=()
  for tenths in "$@"; do
    (( tenths >= 1 && tenths <= max_tenths )) || continue
    [[ -n "${point_run[$tenths]:-}" ]] && continue
    pending+=("$tenths")
  done
  (( ${#pending[@]} )) || return 0
  echo "[FMAX] Round $label: $(for t in "${pending[@]}"; do printf '%s ' "$(to_ns "$t")"; done)ns"
  for tenths in "${pending[@]}"; do
    period="$(to_ns "$tenths")"
    CLOCK_PERIOD_NS="$period" TOP_MODULE="$top_module" \
      "$project_dir/syn/run_dc.sh" > "$log_dir/dc_${period}.log" 2>&1 &
    pids+=("$!")
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}" || {
      echo "[FMAX] FAIL: run_dc.sh failed at $(to_ns "${pending[$i]}") ns" >&2
      failed=1
    }
  done
  (( failed == 0 )) || exit 1
  for tenths in "${pending[@]}"; do
    period="$(to_ns "$tenths")"
    output="$log_dir/dc_${period}.log"
    run="$(sed -n 's|^\[DC\] Evidence: syn/log/||p' "$output")"
    status_file="$project_dir/syn/log/$run/status.tsv"
    wns="$(status_value "$status_file" wns_ns)"
    area="$(status_value "$status_file" cell_area)"
    if awk -v w="$wns" 'BEGIN { exit !(w >= 0) }'; then result=met; point_met[$tenths]=1
    else result=violated; point_met[$tenths]=0; fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$period" "$wns" "$area" "$result" "$run" >> "$log_dir/fmax.tsv"
    point_run[$tenths]="$run"
    point_wns[$tenths]="$wns"
    echo "[FMAX] ${period} ns: WNS ${wns} ns, area ${area} (${result}, ${run})"
  done
}

# Menor período atendido (H) e maior violado abaixo dele (L); 0 se não houver.
bracket() {
  high=0; low=0
  local t
  for t in "${!point_met[@]}"; do
    (( point_met[$t] )) && { (( high == 0 || t < high )) && high="$t"; }
  done
  for t in "${!point_met[@]}"; do
    (( point_met[$t] == 0 && (high == 0 || t < high) && t > low )) && low="$t"
  done
  return 0
}

# 0) Sobre-restrição: o atraso alcançado estima o limite.
run_round overconstraint $(( estimate / 2 ))
oc=$(( estimate / 2 ))
achieved="$(to_tenths_ceil "$(awk -v p="$(to_ns "$oc")" -v w="${point_wns[$oc]}" 'BEGIN { print p - w }')")"
(( achieved > oc )) || achieved=$(( oc + 1 ))
echo "[FMAX] Achieved delay at $(to_ns "$oc") ns: $(to_ns "$achieved") ns"

# 1) Grade grossa até haver um atendido com um violado a até um passo abaixo.
start="$achieved"
round=1
while :; do
  bracket
  if (( high == 0 )); then
    # Só desiste depois de medir o próprio teto: quando a janela da grade
    # alcança ou ultrapassa FMAX_MAX_NS, o teto entra na rodada no lugar dos
    # pontos acima dele.
    if [[ -n "${point_run[$max_tenths]:-}" ]]; then
      echo "[FMAX] FAIL: no met point up to $(to_ns "$max_tenths") ns" >&2
      exit 1
    fi
    points=()
    for (( k = 0; k < jobs; k++ )); do
      if (( start + k * step >= max_tenths )); then points+=("$max_tenths"); break; fi
      points+=($(( start + k * step )))
    done
    run_round "coarse$round" "${points[@]}"
    start=$(( start + jobs * step ))
  elif (( high - low > step )); then
    points=(); for (( k = 1; k <= jobs; k++ )); do
      (( high - k * step > low )) && points+=($(( high - k * step )))
    done
    run_round "coarse$round" "${points[@]}"
  else
    break
  fi
  round=$(( round + 1 ))
done

# 2) Grade fina: todos os períodos de 0,1 ns ainda não medidos no intervalo.
round=1
while :; do
  bracket
  (( high - low > 1 )) || break
  points=(); for (( t = high - 1; t > low && ${#points[@]} < jobs; t-- )); do
    [[ -n "${point_run[$t]:-}" ]] || points+=("$t")
  done
  (( ${#points[@]} )) || break
  run_round "fine$round" "${points[@]}"
  round=$(( round + 1 ))
done

# Ordena os pontos por período para leitura.
{ head -n 1 "$log_dir/fmax.tsv"; tail -n +2 "$log_dir/fmax.tsv" | sort -t$'\t' -k1,1g; } \
  > "$log_dir/fmax.sorted" && mv "$log_dir/fmax.sorted" "$log_dir/fmax.tsv"

# Menor período medido que atende setup, entre todos os pontos sintetizados.
best_tenths="$(awk -F'\t' 'NR > 1 && $4 == "met" { t = int($1 * 10 + 0.5); if (!n++ || t < b) b = t }
  END { print b + 0 }' "$log_dir/fmax.tsv")"
(( best_tenths > 0 )) || { echo "[FMAX] FAIL: no met point" >&2; exit 1; }
high="$best_tenths"
final_run="${point_run[$high]}"
final_status="$project_dir/syn/log/$final_run/status.tsv"
timing_report="$project_dir/syn/log/$final_run/timing.rpt"
period_ns="$(to_ns "$high")"
fmax_mhz="$(awk -v p="$period_ns" 'BEGIN { printf "%.2f", 1000 / p }')"
startpoint="$(awk '/^  Startpoint:/ { print $2; exit }' "$timing_report")"
endpoint="$(awk '/^  Endpoint:/ { print $2; exit }' "$timing_report")"
# Pontos violados acima do período final indicam não monotonicidade do compile_ultra.
anomalies="$(awk -F'\t' -v p="$period_ns" 'NR > 1 && $4 == "violated" && $1 + 0 > p + 0 { n++ } END { print n + 0 }' "$log_dir/fmax.tsv")"
{
  printf 'tool\tdc_fmax\n'
  printf 'top\t%s\n' "$top_module"
  printf 'criterion\tsmallest_measured_period_with_setup_wns_ge_0\n'
  printf 'strategy\toverconstrained_estimate_then_parallel_grid\n'
  printf 'jobs\t%s\n' "$jobs"
  printf 'coarse_step_ns\t%s\n' "$(to_ns "$step")"
  printf 'overconstraint_period_ns\t%s\n' "$(to_ns "$oc")"
  printf 'overconstraint_achieved_ns\t%s\n' "$(to_ns "$achieved")"
  printf 'resolution_ns\t0.1\n'
  printf 'min_period_ns\t%s\n' "$period_ns"
  printf 'fmax_mhz\t%s\n' "$fmax_mhz"
  printf 'wns_ns\t%s\n' "${point_wns[$high]}"
  printf 'cell_area\t%s\n' "$(status_value "$final_status" cell_area)"
  printf 'leaf_cells\t%s\n' "$(status_value "$final_status" leaf_cells)"
  printf 'sequential_cells\t%s\n' "$(status_value "$final_status" sequential_cells)"
  printf 'dc_run\t%s\n' "$final_run"
  # Maior período medido abaixo do escolhido que viola setup, se houver.
  neighbor="$(awk -F'\t' -v b="$high" 'NR > 1 && $4 == "violated" {
      t = int($1 * 10 + 0.5); if (t < b && t > n) n = t } END { print n + 0 }' "$log_dir/fmax.tsv")"
  if (( neighbor > 0 )); then
    printf 'violated_period_ns\t%s\n' "$(to_ns "$neighbor")"
    printf 'violated_dc_run\t%s\n' "${point_run[$neighbor]}"
  fi
  printf 'critical_startpoint\t%s\n' "$startpoint"
  printf 'critical_endpoint\t%s\n' "$endpoint"
  printf 'points\t%s\n' "$(( $(wc -l < "$log_dir/fmax.tsv") - 1 ))"
  printf 'violated_points_above_min\t%s\n' "$anomalies"
  for key in max_transition_violations max_transition_worst_slack \
             max_capacitance_violations max_capacitance_worst_slack; do
    printf '%s\t%s\n' "$key" "$(status_value "$final_status" "$key")"
  done
} > "$log_dir/status.tsv"
cat "$log_dir/status.tsv"
echo "[FMAX] PASS: $top_module"
