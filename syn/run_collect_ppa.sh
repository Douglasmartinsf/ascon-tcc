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

exec python3 syn/tools/collect_ppa.py \
  --dc-100 ascon=ascon.dc.Bqfrfg \
  --dc-100 ascon_aead128=ascon_aead128.dc.Xj3wf0 \
  --dc-20 ascon=ascon.dc.oSP2NR \
  --dc-20 ascon_aead128=ascon_aead128.dc.GjblbQ \
  --fmax ascon=ascon.fmax.f6a4Sa \
  --fmax ascon_aead128=ascon_aead128.fmax.mvsyMy \
  --fm ascon=ascon.fm.ujnoQ0 \
  --fm ascon_aead128=ascon_aead128.fm.36thAE \
  --power ascon=ascon.power.SSbVxf \
  --power ascon_aead128=ascon_aead128.power.mDbIc6 \
  --gls gls.eHZkQo \
  --latency latency.lY2VBF \
  "$@"
