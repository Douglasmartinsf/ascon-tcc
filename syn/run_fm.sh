#!/usr/bin/env bash
# Verifica com Formality a equivalência entre o RTL de TOP_MODULE e a netlist
# mapeada da execução DC_RUN, usando o SVF dessa mesma execução.
#
# Ambiente:
#   TOP_MODULE  ascon (padrão) ou ascon_aead128
#   TARGET_DB   biblioteca .db usada no mapeamento (obrigatória)
#   DC_RUN      diretório da execução DC em syn/log (ex.: ascon.dc.NPMyt8)
# Saída em syn/log/<topo>.fm.XXXXXX/.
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
dc_run="${DC_RUN:-}"
if ! [[ "$dc_run" =~ ^[A-Za-z0-9_.-]+$ && "$dc_run" == "$top_module".dc.* &&
        -r "$project_dir/syn/netlist/$dc_run/${top_module}_mapped.v" &&
        -r "$project_dir/syn/mapped/$dc_run/${top_module}.svf" ]]; then
  echo "DC_RUN must name a $top_module DC run with netlist and SVF" >&2
  exit 2
fi
grep -Fxq "[DC] PASS: $top_module" "$project_dir/syn/log/$dc_run/dc.log" || {
  echo "DC_RUN $dc_run did not pass" >&2
  exit 2
}

mkdir -p "$project_dir/syn/log"
log_dir="$(mktemp -d "$project_dir/syn/log/${top_module}.fm.XXXXXX")"
export TOP_MODULE="$top_module" DC_RUN="$dc_run"
export TARGET_DB="$(cd "$(dirname "$TARGET_DB")" && pwd)/$(basename "$TARGET_DB")"
export ASCON_FM_RUN="${log_dir##*/}"
echo "[FM] Top: $top_module"
echo "[FM] DC run: $dc_run"
echo "[FM] Evidence: ${log_dir#"$project_dir/"}"
cd "$log_dir"

fm_shell -f "$project_dir/syn/script/formality.tcl" > fm.log 2>&1 || true
if [[ -f status.tsv ]]; then
  printf 'library_sha256\t%s\n' "$(sha256sum "$TARGET_DB" | cut -d' ' -f1)" >> status.tsv
fi
grep -Fxq "[FM] PASS: $top_module" fm.log || {
  echo "[FM] FAIL: see ${log_dir#"$project_dir/"}/fm.log" >&2
  exit 1
}
cat status.tsv
echo "[FM] PASS: $top_module"
