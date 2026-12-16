#!/usr/bin/env bash
# Mapeia TOP_MODULE com Design Compiler usando a biblioteca TARGET_DB.
# DC_MAX_TRANSITION_NS aplica um limite de transição só nesta execução.
# DC_WIRE_LOAD=70000 ou zero força a política de fio no topo inteiro.
# DC_RTL_SOURCE=frozen_v12 seleciona a cópia congelada do ascon a 100 ns.
# DC_RTL_SOURCE=rprimas_v4 habilita o topo ascon_core da revisão externa fixada.
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$project_dir/syn/lib/dc_run.sh"
top_module="${TOP_MODULE:-ascon}"
case "$top_module" in
  ascon|ascon_aead128|ascon_core) ;;
  *) echo "Unsupported TOP_MODULE: $top_module" >&2; exit 2 ;;
esac
if [[ -z "${TARGET_DB:-}" || ! -r "$TARGET_DB" ]]; then
  echo "TARGET_DB must name a readable .db library" >&2
  exit 2
fi
if [[ -n "${CLOCK_PERIOD_NS:-}" ]] &&
   ! [[ "$CLOCK_PERIOD_NS" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
  echo "CLOCK_PERIOD_NS must be a positive number" >&2
  exit 2
fi
if [[ -n "${DC_MAX_TRANSITION_NS:-}" ]] &&
   (! [[ "$DC_MAX_TRANSITION_NS" =~ ^[0-9]+([.][0-9]+)?$ ]] ||
    ! awk -v limit="$DC_MAX_TRANSITION_NS" 'BEGIN { exit !(limit > 0) }'); then
  echo "DC_MAX_TRANSITION_NS deve ser um número positivo" >&2
  exit 2
fi
case "${DC_WIRE_LOAD:-auto}" in
  auto|70000|zero) ;;
  *) echo "DC_WIRE_LOAD deve ser auto, 70000 ou zero" >&2; exit 2 ;;
esac
case "${DC_RTL_SOURCE:-active}" in
  active) ;;
  frozen_v12)
    if [[ "$top_module" != ascon ]] || ! awk -v period="${CLOCK_PERIOD_NS:-100}" \
         'BEGIN { exit !(period == 100) }'; then
      echo "DC_RTL_SOURCE=frozen_v12 requer ascon a 100 ns" >&2
      exit 2
    fi
    (cd "$project_dir/baselines/ascon-core-v1" && sha256sum --check SHA256SUMS)
    ;;
  rprimas_v4)
    external_dir="$project_dir/third_party/ascon-verilog"
    if [[ "$top_module" != ascon_core ]] ||
       [[ "$(git -C "$external_dir" rev-parse --show-toplevel)" != "$external_dir" ]] ||
       [[ "$(git -C "$external_dir" rev-parse HEAD)" != 20381a4b0a720a53555a6de0ab9bf33ae568f1e9 ]] ||
       [[ -n "$(git -C "$external_dir" status --porcelain)" ]]; then
      echo "rprimas_v4 requer ascon_core e um checkout limpo da revisão fixada" >&2
      exit 2
    fi
    ;;
  *) echo "DC_RTL_SOURCE inválido" >&2; exit 2 ;;
esac
if [[ "$top_module" == ascon_core && "${DC_RTL_SOURCE:-active}" != rprimas_v4 ]]; then
  echo "ascon_core requer DC_RTL_SOURCE=rprimas_v4" >&2
  exit 2
fi

mkdir -p "$project_dir/syn/log"
log_dir="$(mktemp -d "$project_dir/syn/log/${top_module}.dc.XXXXXX")"
export TOP_MODULE="$top_module"
export TARGET_DB="$(cd "$(dirname "$TARGET_DB")" && pwd)/$(basename "$TARGET_DB")"
export ASCON_SYN_RUN="${log_dir##*/}"
echo "[DC] Top: $top_module"
echo "[DC] Evidence: ${log_dir#"$project_dir/"}"
cd "$log_dir"

dc_shell -f "$project_dir/syn/script/synthesize_dc.tcl" > dc.log 2>&1 || true
grep -Fxq "[DC] PASS: $top_module" dc.log || {
  echo "[DC] FAIL: see ${log_dir#"$project_dir/"}/dc.log" >&2
  exit 1
}
printf 'library_sha256\t%s\n' "$(sha256sum "$TARGET_DB" | cut -d' ' -f1)" >> status.tsv
# Violações de regras de projeto (DRC) que permanecem após o mapeamento:
# quantidade de nets e pior folga, por regra.
for rule in max_transition max_capacitance; do
  awk -v rule="$rule" '
    /^   [a-z_]+$/ { section = $1 }
    section == rule && /\(VIOLATED\)/ && !/PIN :/ {
      count++; slack = $(NF - 1) + 0; if (count == 1 || slack < worst) worst = slack
    }
    END { printf "%s_violations\t%d\n%s_worst_slack\t%s\n", rule, count, rule, count ? worst : 0 }
  ' constraints.rpt >> status.tsv
done
# Hashes dos artefatos produzidos, conferidos pelas etapas que os consomem
# (syn/lib/dc_run.sh) e pelo coletor.
for kind in netlist sdf ddc svf; do
  artifact="$(dc_artifact_path "$project_dir" "$top_module" "$ASCON_SYN_RUN" "$kind")"
  [[ -r "$artifact" ]] || { echo "[DC] FAIL: missing $kind ($artifact)" >&2; exit 1; }
  printf '%s_sha256\t%s\n' "$kind" "$(sha256sum "$artifact" | cut -d' ' -f1)" >> status.tsv
done
cat status.tsv
