#!/usr/bin/env bash
# Regera results/synthesis/ppa.csv, ppa_blocos.csv, ppa_fontes.tsv e
# results/synthesis/tabelas/ (*.tex para o Overleaf e *.dat para pgfplots).
#
# Os IDs abaixo são os da execução de referência (SAED32 HVT
# saed32hvt_ss0p75v125c, RTL congelado): DC a 100 ns (canônico) e a 20 ns,
# busca de fmax, Formality, potência com SAIF, GLS e latência RTL. Para outra
# execução, chame syn/tools/collect_ppa.py diretamente com os novos IDs.
# Só lê relatórios em syn/log/ e sim/work/; não executa DC, Formality nem VCS.
# Argumentos extras são repassados ao script (ex.: --out tmp/ppa).
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"

exec python3 syn/tools/collect_ppa.py \
  --dc-100 ascon=ascon.dc.NPMyt8 \
  --dc-100 ascon_aead128=ascon_aead128.dc.Z6bre3 \
  --dc-20 ascon=ascon.dc.wArCxm \
  --dc-20 ascon_aead128=ascon_aead128.dc.hBmcgX \
  --fmax ascon=ascon.fmax.oI9H59 \
  --fmax ascon_aead128=ascon_aead128.fmax.3DabSA \
  --fm ascon=ascon.fm.xUuUkz \
  --fm ascon_aead128=ascon_aead128.fm.LDYDmq \
  --power ascon=ascon.power.jZGUPA \
  --power ascon_aead128=ascon_aead128.power.mXPyw0 \
  --gls gls.casZdZ \
  --latency latency.44DTS8 \
  "$@"
