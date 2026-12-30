#!/usr/bin/env bash
# Regera results/synthesis/ppa.csv, ppa_blocos.csv, ppa_fontes.tsv e
# results/synthesis/tabelas/ (*.tex para o Overleaf e *.dat para pgfplots).
#
# Os IDs abaixo são os da execução de referência publicada em results/
# (SAED32 HVT saed32hvt_ss0p75v125c, RTL congelado). Eles apontam para
# diretórios de syn/log/ e sim/work/, que não são versionados: só existem na
# máquina que gerou os resultados. Para reproduzir a partir de um checkout,
# use ./syn/run_ppa_flow.sh, que executa todas as medições dos dois topos e
# chama syn/tools/collect_ppa.py com os IDs novos (registrados em
# syn/log/ppa.<id>/runs.tsv e collect.cmd).
# Só lê relatórios; não executa DC, Formality nem VCS. O coletor valida as
# execuções antes de gravar qualquer saída. Argumentos extras são repassados
# ao script (ex.: --out tmp/ppa).
# PPA_COMMON_RULE=1 gera as tabelas publicadas (regra comum de envio).
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"

legacy_power=ascon.power.MxwTe9
latency=latency.9btQwj
common_args=()
case "${PPA_COMMON_RULE:-0}" in
  0) ;;
  1)
    legacy_power=ascon.power.lJ2MBb
    common_args+=(--gls-ascon-comum gls.sPxF6G)
    ;;
  *) echo "PPA_COMMON_RULE deve ser 0 ou 1" >&2; exit 2 ;;
esac

exec python3 syn/tools/collect_ppa.py \
  --dc-100 ascon=ascon.dc.VFdmo9 \
  --dc-100 ascon_aead128=ascon_aead128.dc.Eiq2d8 \
  --dc-20 ascon=ascon.dc.z3vVFK \
  --dc-20 ascon_aead128=ascon_aead128.dc.T9cQeu \
  --fmax ascon=ascon.fmax.Qunki4 \
  --fmax ascon_aead128=ascon_aead128.fmax.3oePun \
  --fm ascon=ascon.fm.2q5KUj \
  --fm ascon_aead128=ascon_aead128.fm.2tjwLD \
  --power "ascon=$legacy_power" \
  --power ascon_aead128=ascon_aead128.power.aeLBG0 \
  --gls gls.kLhg1H \
  --latency "$latency" \
  "${common_args[@]}" \
  "$@"
