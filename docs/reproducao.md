# Reprodução dos experimentos

Execute os comandos em Bash na raiz de uma cópia limpa. Para consultar também o projeto original, use `git submodule update --init --recursive`. A [baseline](../baselines/ascon-core-v1/README.md) já faz parte da árvore principal.

## 1. Vetores e referência em software

Com Git, GCC, Python 3 e utilitários GNU, execute os três testes em ordem. Os dois primeiros funcionam sem rede.

```bash
(cd sim/vectors/ascon-aead128 && sha256sum -c SHA256SUMS)
python3 sim/tools/test_stage1.py
./sim/run_reference.sh
```

Espere 11 testes aprovados e 1.089 registros reproduzidos. O último comando clona ascon-c em `sim/reference/ascon-c` e exige a revisão de [ascon-c.rev](../sim/reference/ascon-c.rev) sem alterações. Preserve o histórico completo desse clone, pois a geração v1.2 usa também `b359dc5`. Esses testes independem do simulador HDL.

## 2. Simulação RTL

Com VCS licenciado no PATH, escolha a suíte completa ou o teste isolado do topo. A suíte completa inclui o teste do topo. Consulte a [cobertura por suíte](../sim/README.md).

```bash
./sim/run_stage6_truncation.sh
./sim/run_latency.sh
./sim/run_latency_long.sh
```

Para testar apenas as portas públicas no modo padrão, use `./sim/run_top_vcs.sh`. Guarde os IDs informados em cada execução de `sim/work/`. A comparação de latência usa a coluna da regra comum do legado.

## 3. Mapeamento, equivalência e potência

Configure Design Compiler, Formality e VCS. Exporte `TARGET_DB` com o caminho absoluto de `saed32hvt_ss0p75v125c.db` e `CELL_VERILOG` com o arquivo de modelos correspondente. Esses arquivos são externos. A simulação com atrasos converte o SDF com `sim/tools/sdf_cond.py`, chamado por `sim/run_gls_vcs.sh`. O SDC supõe capacitância em fF, unidade da SAED32. Com uma biblioteca em pF, troque `output_load` de 45 para 0,045. Confira o hash da biblioteca e as versões no [relatório de síntese](../results/synthesis/etapa-ppa.md).

Para mapear um único topo, escolha `TOP_MODULE=ascon ./syn/run_dc.sh` ou `TOP_MODULE=ascon_aead128 ./syn/run_dc.sh`. Para o fluxo de referência dos dois topos, use um diretório novo e preserve as tabelas publicadas.

```bash
mkdir -p tmp
destino=$(mktemp -d tmp/ppa.XXXXXX)
PPA_OUT="$destino" ./syn/run_ppa_flow.sh
```

Consulte `runs.tsv` e `collect.cmd` na pasta criada em `syn/log/ppa.*`. A busca de período executa sínteses em paralelo. Ajuste `FMAX_JOBS` às licenças disponíveis. Esse valor também define os pontos testados. Para repetir a busca publicada, mantenha o padrão 4.

## 4. Regra comum de envio

O `run_ppa_flow.sh` já repete a simulação do legado com envio antecipado e usa essa atividade na potência e nas tabelas. Os comandos abaixo refazem só essa etapa e geram o CSV resumido. Defina as variáveis com os IDs locais, sem o prefixo da pasta. Use a síntese de 100 ns. Após cada comando, registre o novo identificador antes de prosseguir.

```bash
GLS_TOPS=ascon DC_RUN_ASCON="${DC_LEGADO:?}" ./sim/run_gls_common_vcs.sh
TOP_MODULE=ascon GLS_RUN="${GLS_LEGADO:?}" ./syn/run_power.sh
python3 syn/tools/collect_ppa_common.py --latency "${LATENCIA:?}" \
  --scenario "$GLS_LEGADO" "${GLS_AEAD:?}" "${POT_LEGADO:?}" "${POT_AEAD:?}" \
  --out "${destino:?}/ppa-regra-comum.csv"
```

Use para AEAD128 os IDs da GLS e da potência do fluxo de referência, que já aplica a regra comum. Compare o CSV com a [tabela publicada](../results/synthesis/ppa-regra-comum.csv). O comando `PPA_COMMON_RULE=1 ./syn/run_collect_ppa.sh` regenera as tabelas publicadas a partir dos logs da máquina original. Um clone novo não contém esses logs.
