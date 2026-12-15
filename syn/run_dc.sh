#!/usr/bin/env bash
# Mapeia TOP_MODULE com Design Compiler usando a biblioteca TARGET_DB.
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$project_dir/syn/lib/dc_run.sh"
top_module="${TOP_MODULE:-ascon}"
case "$top_module" in
  ascon|ascon_aead128) ;;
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

mkdir -p "$project_dir/syn/log"
log_dir="$(mktemp -d "$project_dir/syn/log/${top_module}.dc.XXXXXX")"
export TOP_MODULE="$top_module"
export TARGET_DB="$(cd "$(dirname "$TARGET_DB")" && pwd)/$(basename "$TARGET_DB")"
export ASCON_SYN_RUN="${log_dir##*/}"
echo "[DC] Top: $top_module"
echo "[DC] Evidence: ${log_dir#"$project_dir/"}"
cd "$log_dir"

dc_shell -f "$project_dir/syn/script/synthesize_dc.tcl" > dc.log 2>&1 || true
printf 'library_sha256\t%s\n' "$(sha256sum "$TARGET_DB" | cut -d' ' -f1)" >> status.tsv
grep -Fxq "[DC] PASS: $top_module" dc.log || {
  echo "[DC] FAIL: see ${log_dir#"$project_dir/"}/dc.log" >&2
  exit 1
}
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
