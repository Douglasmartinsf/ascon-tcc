# Funções comuns às etapas que consomem uma execução de syn/run_dc.sh
# (Formality, simulação da netlist e potência). Use com "source".
#
# O run_dc.sh registra em status.tsv o SHA-256 de cada artefato que produz
# (netlist, sdf, ddc e svf). As etapas seguintes conferem esses hashes e o
# período da síntese antes de chamar a ferramenta, para que uma netlist de
# outro período ou um arquivo alterado depois da síntese seja recusado já na
# entrada, e não só na coleta das métricas.

dc_status_value() { awk -F'\t' -v k="$2" '$1 == k { print $2 }' "$1"; }

# Caminho de um artefato da execução DC: dc_artifact_path <raiz> <topo> <execução> <tipo>
dc_artifact_path() {
  case "$4" in
    netlist) echo "$1/syn/netlist/$3/$2_mapped.v" ;;
    sdf) echo "$1/syn/netlist/$3/$2_mapped.sdf" ;;
    ddc) echo "$1/syn/mapped/$3/$2.ddc" ;;
    svf) echo "$1/syn/mapped/$3/$2.svf" ;;
    *) echo "unknown DC artifact: $4" >&2; return 2 ;;
  esac
}

# require_dc_run <raiz> <topo> <execução> <período ns ou ""> [tipo...]
# Retorna 2 se a execução não for uma síntese aprovada do topo, se o período
# registrado diferir do esperado (quando informado) ou se algum dos artefatos
# pedidos faltar ou tiver hash diferente do registrado na síntese.
require_dc_run() {
  local root="$1" top="$2" run="$3" period="$4" kind path expected actual status
  shift 4
  status="$root/syn/log/$run/status.tsv"
  if ! [[ "$run" =~ ^[A-Za-z0-9_.-]+$ && "$run" == "$top".dc.* && -r "$status" ]] ||
     ! grep -Fxq "[DC] PASS: $top" "$root/syn/log/$run/dc.log" 2>/dev/null; then
    echo "'$run' is not an approved $top DC run" >&2
    return 2
  fi
  if [[ -n "$period" ]] &&
     ! awk -v a="$(dc_status_value "$status" clock_period_ns)" -v b="$period" \
         'BEGIN { exit !(a != "" && a - b < 1e-4 && b - a < 1e-4) }'; then
    echo "$run was synthesized at $(dc_status_value "$status" clock_period_ns) ns," \
         "but this step needs $period ns" >&2
    return 2
  fi
  for kind in "$@"; do
    path="$(dc_artifact_path "$root" "$top" "$run" "$kind")" || return 2
    expected="$(dc_status_value "$status" "${kind}_sha256")"
    if [[ -z "$expected" ]]; then
      echo "$run: status.tsv has no ${kind}_sha256 (rerun syn/run_dc.sh)" >&2
      return 2
    fi
    if [[ ! -r "$path" ]]; then
      echo "$run: missing $kind ($path)" >&2
      return 2
    fi
    actual="$(sha256sum "$path" | cut -d' ' -f1)"
    if [[ "$actual" != "$expected" ]]; then
      echo "$run: $kind differs from the SHA-256 recorded by run_dc.sh" >&2
      return 2
    fi
  done
}
