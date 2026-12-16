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
dc_run="${DC_RUN:-}"
# A netlist e o SVF lidos pelo Formality precisam ter os hashes registrados
# pela síntese (syn/lib/dc_run.sh).
require_dc_run "$project_dir" "$top_module" "$dc_run" "" netlist svf || {
  echo "DC_RUN must name an approved $top_module DC run with intact netlist and SVF" >&2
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
  {
    printf 'library_sha256\t%s\n' "$(sha256sum "$TARGET_DB" | cut -d' ' -f1)"
    for kind in netlist svf; do
      printf '%s_sha256\t%s\n' "$kind" \
        "$(sha256sum "$(dc_artifact_path "$project_dir" "$top_module" "$dc_run" "$kind")" | cut -d' ' -f1)"
    done
  } >> status.tsv
fi
grep -Fxq "[FM] PASS: $top_module" fm.log || {
  echo "[FM] FAIL: see ${log_dir#"$project_dir/"}/fm.log" >&2
  exit 1
}
cat status.tsv
echo "[FM] PASS: $top_module"
