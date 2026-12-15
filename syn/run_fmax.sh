#!/usr/bin/env bash
# Busca binária do menor período de clock com WNS >= 0 para TOP_MODULE.
# Cada ponto é uma execução completa de syn/run_dc.sh com CLOCK_PERIOD_NS;
# o fluxo de síntese não é duplicado aqui. Como o compile_ultra muda a lógica
# com o período, o resultado é sempre um ponto efetivamente sintetizado.
#
# Ambiente:
#   TOP_MODULE       ascon (padrão) ou ascon_aead128
#   TARGET_DB        biblioteca .db (obrigatória; repassada a run_dc.sh)
#   DC_REFERENCE_RUN execução DC já aprovada (ex.: ascon.dc.NPMyt8), usada só
#                    para estimar o primeiro ponto (período - WNS); opcional
#   FMAX_START_NS    primeiro ponto explícito; tem precedência sobre a estimativa
#   FMAX_MAX_NS      teto da busca (padrão 100)
# Resolução fixa de 0,1 ns. Saída em syn/log/<topo>.fmax.XXXXXX/.
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
top_module="${TOP_MODULE:-ascon}"
case "$top_module" in
  ascon|ascon_aead128) ;;
  *) echo "Unsupported TOP_MODULE: $top_module" >&2; exit 2 ;;
esac
if [[ -z "${TARGET_DB:-}" || ! -r "$TARGET_DB" ]]; then
  echo "TARGET_DB must name a readable .db library" >&2
  exit 2
fi
number_re='^[0-9]+([.][0-9]+)?$'
for name in FMAX_START_NS FMAX_MAX_NS; do
  if [[ -n "${!name:-}" ]] && ! [[ "${!name}" =~ $number_re ]]; then
    echo "$name must be a positive number" >&2
    exit 2
  fi
done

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
if [[ -n "${FMAX_START_NS:-}" ]]; then
  start_tenths="$(to_tenths_ceil "$FMAX_START_NS")"
elif [[ -n "${DC_REFERENCE_RUN:-}" ]]; then
  reference_status="$project_dir/syn/log/$DC_REFERENCE_RUN/status.tsv"
  [[ "$DC_REFERENCE_RUN" == "$top_module".dc.* && -r "$reference_status" ]] || {
    echo "DC_REFERENCE_RUN must name an existing $top_module DC run" >&2
    exit 2
  }
  start_tenths="$(to_tenths_ceil "$(awk -v p="$(status_value "$reference_status" clock_period_ns)" \
    -v w="$(status_value "$reference_status" wns_ns)" 'BEGIN { print p - w }')")"
  echo "[FMAX] Estimate from $DC_REFERENCE_RUN: $(to_ns "$start_tenths") ns"
else
  start_tenths="$max_tenths"
fi
(( start_tenths >= 1 && start_tenths <= max_tenths )) || start_tenths="$max_tenths"

printf 'period_ns\twns_ns\tcell_area\tresult\tdc_run\n' > "$log_dir/fmax.tsv"
declare -A point_run point_wns

# Sintetiza um ponto e define point_pass (1 se WNS >= 0).
run_point() {
  local tenths="$1" period output run status_file wns area result
  period="$(to_ns "$tenths")"
  output="$log_dir/dc_${period}.log"
  echo "[FMAX] Synthesizing period ${period} ns"
  if ! CLOCK_PERIOD_NS="$period" TOP_MODULE="$top_module" \
      "$project_dir/syn/run_dc.sh" > "$output" 2>&1; then
    echo "[FMAX] FAIL: run_dc.sh failed at ${period} ns; see ${output#"$project_dir/"}" >&2
    exit 1
  fi
  run="$(sed -n 's|^\[DC\] Evidence: syn/log/||p' "$output")"
  status_file="$project_dir/syn/log/$run/status.tsv"
  wns="$(status_value "$status_file" wns_ns)"
  area="$(status_value "$status_file" cell_area)"
  if awk -v w="$wns" 'BEGIN { exit !(w >= 0) }'; then result=met; point_pass=1
  else result=violated; point_pass=0; fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$period" "$wns" "$area" "$result" "$run" >> "$log_dir/fmax.tsv"
  point_run[$tenths]="$run"
  point_wns[$tenths]="$wns"
  echo "[FMAX] ${period} ns: WNS ${wns} ns, area ${area} (${result}, ${run})"
}

# 1) Limite superior aprovado: parte da estimativa e sobe 25 % por passo.
high="$start_tenths"
while :; do
  run_point "$high"
  (( point_pass )) && break
  if (( high >= max_tenths )); then
    echo "[FMAX] FAIL: no met point up to $(to_ns "$max_tenths") ns" >&2
    exit 1
  fi
  high=$(( high * 5 / 4 > high ? high * 5 / 4 : high + 1 ))
  (( high <= max_tenths )) || high="$max_tenths"
done

# 2) Limite inferior violado: reduz pela metade até falhar (0 é o piso implícito).
low=0
candidate=$(( high / 2 ))
while (( candidate >= 1 )); do
  run_point "$candidate"
  if (( point_pass )); then
    high="$candidate"
    candidate=$(( high / 2 ))
  else
    low="$candidate"
    break
  fi
done

# 3) Bisseção até a resolução de 0,1 ns.
while (( high - low > 1 )); do
  middle=$(( (low + high) / 2 ))
  run_point "$middle"
  if (( point_pass )); then high="$middle"; else low="$middle"; fi
done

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
  printf 'resolution_ns\t0.1\n'
  printf 'min_period_ns\t%s\n' "$period_ns"
  printf 'fmax_mhz\t%s\n' "$fmax_mhz"
  printf 'wns_ns\t%s\n' "${point_wns[$high]}"
  printf 'cell_area\t%s\n' "$(status_value "$final_status" cell_area)"
  printf 'leaf_cells\t%s\n' "$(status_value "$final_status" leaf_cells)"
  printf 'sequential_cells\t%s\n' "$(status_value "$final_status" sequential_cells)"
  printf 'dc_run\t%s\n' "$final_run"
  if (( low > 0 )); then
    printf 'violated_period_ns\t%s\n' "$(to_ns "$low")"
    printf 'violated_dc_run\t%s\n' "${point_run[$low]}"
  fi
  printf 'critical_startpoint\t%s\n' "$startpoint"
  printf 'critical_endpoint\t%s\n' "$endpoint"
  printf 'points\t%s\n' "$(( $(wc -l < "$log_dir/fmax.tsv") - 1 ))"
  printf 'violated_points_above_min\t%s\n' "$anomalies"
} > "$log_dir/status.tsv"
cat "$log_dir/status.tsv"
echo "[FMAX] PASS: $top_module"
