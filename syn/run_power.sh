#!/usr/bin/env bash
# Estima a potência de uma netlist DC com a atividade SAIF da simulação com netlist.
# Uso: TOP_MODULE=<topo> TARGET_DB=<.db> DC_RUN=<topo>.dc.<id> SAIF=<arquivo>
#      SAIF_INSTANCE=<tb>/<dut> [CLOCK_PERIOD_NS=<ns>] ./syn/run_power.sh
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
top_module="${TOP_MODULE:-}"
case "$top_module" in
  ascon|ascon_aead128) ;;
  *) echo "TOP_MODULE must be ascon or ascon_aead128" >&2; exit 2 ;;
esac
for name in TARGET_DB SAIF; do
  if [[ -z "${!name:-}" || ! -r "${!name}" ]]; then
    echo "$name must name a readable file" >&2
    exit 2
  fi
done
if [[ -z "${DC_RUN:-}" || -z "${SAIF_INSTANCE:-}" ]]; then
  echo "DC_RUN and SAIF_INSTANCE must be set" >&2
  exit 2
fi

absolute() { echo "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; }
mkdir -p "$project_dir/syn/log"
log_dir="$(mktemp -d "$project_dir/syn/log/${top_module}.power.XXXXXX")"
export TOP_MODULE="$top_module"
export TARGET_DB="$(absolute "$TARGET_DB")"
export SAIF="$(absolute "$SAIF")"
export POWER_RUN="${log_dir##*/}"
echo "[POWER] Top: $top_module"
echo "[POWER] Evidence: ${log_dir#"$project_dir/"}"
cd "$log_dir"

dc_shell -f "$project_dir/syn/script/power_dc.tcl" > dc.log 2>&1 || true
grep -Fxq "[POWER] PASS: $top_module" dc.log || {
  echo "[POWER] FAIL: see ${log_dir#"$project_dir/"}/dc.log" >&2
  exit 1
}

# Converte os totais do relatório para µW e registra a cobertura da anotação.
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
match = re.search(r"^\s*Nets\s+(\d+)\s*\(\s*([0-9.]+)%\)\s+\d+\s*\(\s*([0-9.]+)%\)\s+(\d+)",
                  saif, re.M)
if match:
    print(f"nets_annotated_pct\t{match.group(2)}")
EOF
cat status.tsv
