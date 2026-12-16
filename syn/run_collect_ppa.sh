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
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"

legacy_power=ascon.power.2uHCFB
latency=latency.NC23Il
common_args=()
case "${PPA_COMMON_RULE:-0}" in
  0) ;;
  1)
    legacy_power=ascon.power.WobbN1
    latency=latency.jyl2CP
    common_args+=(--gls-ascon-comum gls.7MmNB2)
    ;;
  *) echo "PPA_COMMON_RULE deve ser 0 ou 1" >&2; exit 2 ;;
esac

exec python3 syn/tools/collect_ppa.py \
  --dc-100 ascon=ascon.dc.1q9KM1 \
  --dc-100 ascon_aead128=ascon_aead128.dc.KIpjgJ \
  --dc-20 ascon=ascon.dc.KmqvN9 \
  --dc-20 ascon_aead128=ascon_aead128.dc.xyTWuT \
  --fmax ascon=ascon.fmax.UGaR39 \
  --fmax ascon_aead128=ascon_aead128.fmax.z022vm \
  --fm ascon=ascon.fm.gh80X1 \
  --fm ascon_aead128=ascon_aead128.fm.y3oiWp \
  --power "ascon=$legacy_power" \
  --power ascon_aead128=ascon_aead128.power.GbruMF \
  --gls gls.Z6eF7U \
  --latency "$latency" \
  "${common_args[@]}" \
  "$@"
