#!/usr/bin/env bash
# Estima a potência de uma netlist DC com a atividade SAIF da simulação com
# netlist (sim/run_gls_vcs.sh). A execução DC, o SAIF, a instância e o período
# vêm do gls.tsv da GLS, para que potência e atividade sejam sempre da mesma
# netlist e do mesmo relógio.
# Uso: TOP_MODULE=<topo> TARGET_DB=<.db> GLS_RUN=gls.<id> ./syn/run_power.sh
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$project_dir/syn/lib/dc_run.sh"
top_module="${TOP_MODULE:-}"
case "$top_module" in
  ascon|ascon_aead128) ;;
  *) echo "TOP_MODULE must be ascon or ascon_aead128" >&2; exit 2 ;;
esac
if [[ -z "${TARGET_DB:-}" || ! -r "$TARGET_DB" ]]; then
  echo "TARGET_DB must name a readable file" >&2
  exit 2
fi
gls_run="${GLS_RUN:-}"
gls_dir="$project_dir/sim/work/$gls_run/$top_module"
if ! [[ "$gls_run" =~ ^gls\.[A-Za-z0-9_]+$ && -r "$gls_dir/gls.tsv" ]]; then
  echo "GLS_RUN must name a GLS run with $top_module/gls.tsv" >&2
  exit 2
fi
gls_value() { awk -F'\t' -v k="$1" '$1 == k { print $2 }' "$gls_dir/gls.tsv"; }
dc_run="$(gls_value dc_run)"
clock_period_ns="$(gls_value clock_period_ns)"
saif="$gls_dir/$(gls_value saif)"
[[ "$(gls_value top)" == "$top_module" ]] || {
  echo "gls.tsv describes '$(gls_value top)', not $top_module" >&2
  exit 2
}
[[ "$(sha256sum "$saif" | cut -d' ' -f1)" == "$(gls_value saif_sha256)" ]] || {
  echo "SAIF differs from the hash recorded in gls.tsv" >&2
  exit 2
}
# A síntese precisa ter o período do relógio simulado e o DDC lido pelo DC
# precisa ser o da síntese. A netlist e o SDF que a GLS simulou também têm de
# ser os dessa síntese, para que a atividade corresponda ao DDC estimado.
require_dc_run "$project_dir" "$top_module" "$dc_run" "$clock_period_ns" ddc || exit 2
dc_status="$project_dir/syn/log/$dc_run/status.tsv"
for kind in netlist sdf; do
  [[ "$(gls_value "${kind}_sha256")" == "$(dc_status_value "$dc_status" "${kind}_sha256")" ]] || {
    echo "GLS simulated a $kind different from the one recorded by $dc_run" >&2
    exit 2
  }
done

mkdir -p "$project_dir/syn/log"
log_dir="$(mktemp -d "$project_dir/syn/log/${top_module}.power.XXXXXX")"
export TOP_MODULE="$top_module"
export TARGET_DB="$(cd "$(dirname "$TARGET_DB")" && pwd)/$(basename "$TARGET_DB")"
export DC_RUN="$dc_run"
export SAIF="$saif"
export SAIF_INSTANCE="$(gls_value saif_instance)"
export CLOCK_PERIOD_NS="$clock_period_ns"
export POWER_RUN="${log_dir##*/}"
echo "[POWER] Top: $top_module"
echo "[POWER] Evidence: ${log_dir#"$project_dir/"}"
cd "$log_dir"

dc_shell -f "$project_dir/syn/script/power_dc.tcl" > dc.log 2>&1 || true
grep -Fxq "[POWER] PASS: $top_module" dc.log || {
  echo "[POWER] FAIL: see ${log_dir#"$project_dir/"}/dc.log" >&2
  exit 1
}

# Converte os totais do relatório para µW e registra a anotação e os
# conflitos de atividade (PWR-19: o DC usa a maior taxa entre os objetos da
# mesma net, o que torna a estimativa conservadora).
python3 - power.rpt saif.rpt >> status.tsv <<'EOF'
import re
import sys

scale = {"pW": 1e-6, "nW": 1e-3, "uW": 1.0, "mW": 1e3, "W": 1e6}
power = open(sys.argv[1]).read()
for key, label in (("internal_uw", "Cell Internal Power"),
                   ("switching_uw", "Net Switching Power"),
                   ("dynamic_uw", "Total Dynamic Power"),
                   ("leakage_uw", "Cell Leakage Power")):
    match = re.search(rf"{label}\s*=\s*([0-9.eE+-]+)\s*(pW|nW|uW|mW|W)\b", power)
    if not match:
        sys.exit(f"missing {label}")
    print(f"{key}\t{float(match.group(1)) * scale[match.group(2)]:.6g}")
saif = open(sys.argv[2]).read()
match = re.search(r"^\s*Nets\s+(\d+)\s*\(\s*([0-9.]+)%\)\s+\d+\s*\(\s*([0-9.]+)%\)\s+\d+\s*"
                  r"\(\s*[0-9.]+%\)\s+(\d+)", saif, re.M)
if not match:
    sys.exit("missing SAIF annotation summary")
print(f"nets_annotated_pct\t{match.group(2)}")
conflicts = re.search(r"There are (\d+) switching activity information conflicts", saif)
print(f"saif_conflicts\t{conflicts.group(1) if conflicts else 0}")
EOF
{
  printf 'gls_run\t%s\n' "$gls_run"
  printf 'saif_sha256\t%s\n' "$(sha256sum "$saif" | cut -d' ' -f1)"
  printf 'ddc_sha256\t%s\n' "$(sha256sum "$project_dir/syn/mapped/$dc_run/$top_module.ddc" | cut -d' ' -f1)"
  printf 'library_sha256\t%s\n' "$(sha256sum "$TARGET_DB" | cut -d' ' -f1)"
} >> status.tsv
cat status.tsv
