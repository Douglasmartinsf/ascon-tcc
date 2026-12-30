#!/usr/bin/env bash
# Reproduz, a partir de um checkout, todas as medições da etapa 7 para os dois
# topos e consolida as métricas com syn/tools/collect_ppa.py:
#   1. latência RTL (sim/run_latency.sh);
#   2. por topo: DC a 100 ns; em seguida a busca de frequência máxima dos dois
#      topos em background, enquanto rodam DC a 20 ns e Formality da netlist
#      de 100 ns;
#   3. simulação das netlists de 100 ns com SDF e SAIF (sim/run_gls_vcs.sh) e,
#      no v1.2, com a regra comum de envio (sim/run_gls_common_vcs.sh);
#   4. potência com a atividade da GLS pela regra comum (syn/run_power.sh);
#   5. coleta, com os IDs produzidos nesta execução.
# Os IDs ficam em syn/log/ppa.XXXXXX/runs.tsv, junto com o log de cada passo.
#
# Ambiente:
#   TARGET_DB     biblioteca .db (obrigatória; fora do repositório)
#   CELL_VERILOG  modelos Verilog das células (obrigatório)
#   PPA_OUT       saída da coleta, relativa à raiz (padrão: results/synthesis)
# A busca de frequência máxima domina o tempo: três ou quatro rodadas de
# sínteses paralelas por topo (FMAX_JOBS, padrão 4; os dois topos juntos usam
# 2 x FMAX_JOBS processos DC de cerca de 1 GB cada).
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
for name in TARGET_DB CELL_VERILOG; do
  if [[ -z "${!name:-}" || ! -r "${!name}" ]]; then
    echo "$name must name a readable file" >&2
    exit 2
  fi
done
unset SIM_RUN_DIR CLOCK_PERIOD_NS
tops=(ascon ascon_aead128)

mkdir -p syn/log
flow_dir="$(mktemp -d "$project_dir/syn/log/ppa.XXXXXX")"
runs="$flow_dir/runs.tsv"
printf 'passo\ttopo\tid\n' > "$runs"
echo "[PPA_FLOW] Evidence: ${flow_dir#"$project_dir/"}"

# Executa um passo, guarda o log e devolve o ID anunciado em "Evidence:".
step() {
  local name="$1" tag="$2"
  shift 2
  local log="$flow_dir/$name.log" id
  echo "[PPA_FLOW] $name" >&2
  if ! "$@" > "$log" 2>&1; then
    echo "[PPA_FLOW] FAIL: $name; see ${log#"$project_dir/"}" >&2
    return 1
  fi
  id="$(sed -n "s|^\[$tag\] Evidence: [a-z]*/[a-z]*/||p" "$log" | head -n 1)"
  [[ -n "$id" ]] || { echo "[PPA_FLOW] FAIL: no evidence id in $name" >&2; return 1; }
  echo "$id"
}
record() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$runs"; }

latency="$(step latency latency ./sim/run_latency.sh | tail -n 1)"
record latency - "$latency"

declare -A dc100 dc20 fm fmax power
for top in "${tops[@]}"; do
  dc100[$top]="$(TOP_MODULE=$top step "dc100_$top" DC ./syn/run_dc.sh | tail -n 1)"
  record dc_100ns "$top" "${dc100[$top]}"
done

# As buscas de frequência só dependem da síntese de 100 ns: rodam em
# background (FMAX_JOBS sínteses cada) enquanto 20 ns e Formality seguem.
pids=()
for top in "${tops[@]}"; do
  (TOP_MODULE=$top DC_REFERENCE_RUN=${dc100[$top]} \
     step "fmax_$top" FMAX ./syn/run_fmax.sh | tail -n 1 > "$flow_dir/fmax_$top.id") &
  pids+=("$!")
done
for top in "${tops[@]}"; do
  dc20[$top]="$(TOP_MODULE=$top CLOCK_PERIOD_NS=20 step "dc20_$top" DC ./syn/run_dc.sh | tail -n 1)"
  record dc_20ns "$top" "${dc20[$top]}"
  fm[$top]="$(TOP_MODULE=$top DC_RUN=${dc100[$top]} step "fm_$top" FM ./syn/run_fm.sh | tail -n 1)"
  record fm "$top" "${fm[$top]}"
done
for pid in "${pids[@]}"; do wait "$pid"; done
for top in "${tops[@]}"; do
  fmax[$top]="$(cat "$flow_dir/fmax_$top.id")"
  [[ -n "${fmax[$top]}" ]] || { echo "[PPA_FLOW] FAIL: fmax $top" >&2; exit 1; }
  record fmax "$top" "${fmax[$top]}"
done

gls="$(DC_RUN_ASCON=${dc100[ascon]} DC_RUN_AEAD128=${dc100[ascon_aead128]} \
  step gls gls ./sim/run_gls_vcs.sh | tail -n 1)"
record gls - "$gls"
# As tabelas publicadas usam a regra comum de envio. O testbench do AEAD128 já
# a aplica; o v1.2 repete a simulação com envio antecipado de dados associados.
gls_common="$(GLS_TOPS=ascon DC_RUN_ASCON=${dc100[ascon]} \
  step gls_comum gls ./sim/run_gls_common_vcs.sh | tail -n 1)"
record gls_comum ascon "$gls_common"
declare -A power_gls=([ascon]="$gls_common" [ascon_aead128]="$gls")
for top in "${tops[@]}"; do
  power[$top]="$(TOP_MODULE=$top GLS_RUN=${power_gls[$top]} step "power_$top" POWER ./syn/run_power.sh | tail -n 1)"
  record power "$top" "${power[$top]}"
done

collect=(python3 syn/tools/collect_ppa.py --latency "$latency" --gls "$gls"
         --gls-ascon-comum "$gls_common"
         --out "${PPA_OUT:-results/synthesis}")
for top in "${tops[@]}"; do
  collect+=(--dc-100 "$top=${dc100[$top]}" --dc-20 "$top=${dc20[$top]}"
            --fm "$top=${fm[$top]}" --fmax "$top=${fmax[$top]}"
            --power "$top=${power[$top]}")
done
printf '%q ' "${collect[@]}" > "$flow_dir/collect.cmd"
"${collect[@]}" | tee "$flow_dir/collect.log"
grep -Fxq '[PPA] PASS' "$flow_dir/collect.log"
echo "[PPA_FLOW] PASS"
