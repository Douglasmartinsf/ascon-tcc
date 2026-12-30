# Síntese

O fluxo Fusion Compiler analisa `src/includes.sv`, elabora `TOP_MODULE` (padrão `ascon`), aplica o SDC canônico e gera relatórios de `check_design` e `check_timing`. O outro topo permitido é `ascon_aead128`.

```bash
./syn/run_fc.sh
TOP_MODULE=ascon_aead128 ./syn/run_fc.sh
```

Cada chamada cria um identificador exclusivo `<topo>.<id>`. Logs ficam em `syn/log/<topo>.<id>/`, bibliotecas não mapeadas em `syn/unmapped/<topo>.<id>/`, design/SDC mapeados em `syn/mapped/<topo>.<id>/` e netlists em `syn/netlist/<topo>.<id>/`. A biblioteca HDL fica em `src/work/<topo>.<id>/`. Execuções não sobrescrevem os resultados do outro topo ou de chamadas anteriores.

O diretório de logs contém `fusion.log`, `check_design.rpt`, `check_timing.rpt` e `status.tsv`. O resumo identifica topo, modo (`elaboration` ou `mapped`), retorno das checagens e período do clock. Falhas de análise, elaboração e checagens causam retorno não zero; o executor também exige o marcador de aprovação.

`REFERENCE_LIBRARIES` e `TECHNOLOGY_LIBRARY` mantêm suas funções. Com NDM, o fluxo conserva `compile_fusion -to logic_opto`, relatórios de timing/área/potência e exportação da netlist. Sem NDM, termina após elaboração e checagens.

## Restrições

`script/ascon.sdc` define clock de 100 ns, incerteza de 0,25 ns, latência de 0,35 ns, entrada de 1 ns, saída de 2,958 ns e carga de 45 fF, equivalente aos 0,045 pF do SDC original. Slews de subida: 0,146/0,264 ns; descida: 0,164/0,252 ns. Clock e reset são redes ideais; reset tem caminho falso.

## Mapeamento com Design Compiler

Sem NDM, o mapeamento tecnológico usa o Design Compiler com uma biblioteca `.db` informada por `TARGET_DB`, mantida fora do repositório. Os modelos Verilog das células entram por `CELL_VERILOG`.

```bash
TOP_MODULE=ascon_aead128 [CLOCK_PERIOD_NS=20] ./syn/run_dc.sh
TOP_MODULE=ascon_aead128 DC_RUN=<topo>.dc.<id> ./syn/run_fm.sh
TOP_MODULE=ascon_aead128 DC_REFERENCE_RUN=<topo>.dc.<id> ./syn/run_fmax.sh
TOP_MODULE=ascon_aead128 GLS_RUN=gls.<id> ./syn/run_power.sh
./syn/run_collect_ppa.sh
./syn/run_ppa_flow.sh
```

- `run_dc.sh` (`script/synthesize_dc.tcl`) aplica o SDC canônico, executa `compile_ultra -no_autoungroup` sem clock gating nem retiming e grava em `syn/log/<topo>.dc.<id>/` os relatórios de área por hierarquia, QoR, timing, restrições, referências e potência sem atividade, além de `status.tsv` e do marcador `[DC] PASS`. `syn/mapped/<id>/` recebe `.ddc`, `.svf` e SDC; `syn/netlist/<id>/`, a netlist Verilog e o SDF. O `status.tsv` registra o SHA-256 da netlist, do SDF, do `.ddc` e do `.svf`.
- `CLOCK_PERIOD_NS` altera apenas o período do `ascon.sdc` (padrão 100 ns). A carga de saída, 45, está em fF, unidade da SAED32; outra unidade de biblioteca exige converter o valor.
- `lib/dc_run.sh` reúne a validação comum às etapas que consomem uma síntese: execução aprovada do topo, período esperado e hashes dos artefatos iguais aos registrados pelo `run_dc.sh`. Formality, simulação da netlist e potência a aplicam antes de chamar a ferramenta.
- `run_fm.sh` (`script/formality.tcl`) compara o RTL de `src/includes.sv` com a netlist usando o SVF da execução e exige zero pontos falhos ou não verificados. Confere a netlist e o SVF antes do `fm_shell` e registra os dois hashes no `status.tsv`.
- `run_dc.sh` também registra no `status.tsv` as violações de *max transition* e *max capacitance* que restam após o mapeamento.
- `run_fmax.sh` amostra períodos chamando `run_dc.sh` em cada ponto: uma síntese sobre-restrita (metade do período estimado) dá o atraso alcançado, e grades de 0,5 ns e depois de 0,1 ns, com `FMAX_JOBS` sínteses em paralelo por rodada (padrão 4), cercam a fronteira. O teto `FMAX_MAX_NS` é sempre sintetizado antes de a busca declarar que nenhum período atende setup. Como o `compile_ultra` não é monotônico no período, o resultado é o menor período medido com WNS ≥ 0 entre todos os pontos sintetizados, e não um mínimo garantido.
- `run_power.sh` (`script/power_dc.tcl`) recebe a execução da GLS (`GLS_RUN`) e lê do seu `gls.tsv` a execução DC, o SAIF, a instância e o período, conferindo o hash do SAIF. Antes do `dc_shell`, exige que a síntese tenha o período do relógio simulado, que o `.ddc` tenha o hash registrado pela síntese e que a GLS tenha simulado a netlist e o SDF dessa mesma síntese. Registra potência interna, de chaveamento, dinâmica, de fuga, a cobertura da anotação, os conflitos de atividade (PWR-19) e os hashes do SAIF, do `.ddc` e da biblioteca.
- `run_collect_ppa.sh` chama `tools/collect_ppa.py` com os IDs da execução de referência e gera `results/synthesis/ppa.csv` e as tabelas LaTeX de `results/synthesis/tabelas/`. Antes de gravar, o coletor rejeita execuções reprovadas, períodos trocados, bibliotecas diferentes, artefatos DC com hash diferente do registrado na síntese, GLS, Formality ou potência de outra netlist, SDF, SVF ou `.ddc`, e potência calculada com outro SAIF, instância ou relógio. `PPA_COMMON_RULE=1` gera as tabelas publicadas. Os totais de potência vêm do próprio `power.rpt`; o `status.tsv` só é conferido contra ele.
- `run_ppa_flow.sh` reproduz tudo a partir de um checkout: latência, sínteses de 100 e 20 ns, Formality e frequência máxima dos dois topos, GLS, potência pela regra comum de envio e coleta com os IDs novos, registrados em `syn/log/ppa.<id>/runs.tsv`.

## Estado do desenvolvimento

A elaboração e as checagens FC dos dois topos continuam aprovadas com o SDC parametrizado. O mapeamento usa a SAED32 HVT `saed32hvt_ss0p75v125c`. A 100 ns, o `ascon` ocupa 14.080,6 µm² e o `ascon_aead128`, 35.776,1 µm², ambos com folga positiva e equivalência formal aprovada. Os melhores períodos amostrados com WNS ≥ 0 são 18,0 e 12,5 ns, e as duas netlists passam 800/800 na simulação com SDF. A coleta da regra comum usa `PPA_COMMON_RULE=1 ./syn/run_collect_ppa.sh`. Os resultados de referência e as ocorrências nas novas execuções estão no [relatório PPA](../results/synthesis/etapa-ppa.md) e nos [ensaios complementares](../results/revisao-caps-5-6/RESUMO.md).
