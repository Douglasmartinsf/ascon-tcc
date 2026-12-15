#!/usr/bin/env bash
# Mapeia TOP_MODULE com Design Compiler usando a biblioteca TARGET_DB.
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
cat status.tsv
