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

`script/ascon.sdc` define clock de 100 ns, incerteza de 0,25 ns, latência de 0,35 ns, entrada de 1 ns, saída de 2,958 ns e carga de 0,045 na unidade da biblioteca. Slews de subida: 0,146/0,264 ns; descida: 0,164/0,252 ns. Clock e reset são redes ideais; reset tem caminho falso.

## Mapeamento com Design Compiler

Sem NDM, o mapeamento tecnológico usa o Design Compiler com uma biblioteca `.db` informada por `TARGET_DB`, mantida fora do repositório. Os modelos Verilog das células entram por `CELL_VERILOG`.

```bash
TOP_MODULE=ascon_aead128 [CLOCK_PERIOD_NS=20] ./syn/run_dc.sh
TOP_MODULE=ascon_aead128 DC_RUN=<topo>.dc.<id> ./syn/run_fm.sh
TOP_MODULE=ascon_aead128 DC_REFERENCE_RUN=<topo>.dc.<id> ./syn/run_fmax.sh
TOP_MODULE=ascon_aead128 DC_RUN=<id> SAIF=<arquivo> SAIF_INSTANCE=<tb>/dut ./syn/run_power.sh
./syn/run_collect_ppa.sh
```

- `run_dc.sh` (`script/synthesize_dc.tcl`) aplica o SDC canônico, executa `compile_ultra -no_autoungroup` sem clock gating nem retiming e grava em `syn/log/<topo>.dc.<id>/` os relatórios de área por hierarquia, QoR, timing, restrições, referências e potência sem atividade, além de `status.tsv` e do marcador `[DC] PASS`. `syn/mapped/<id>/` recebe `.ddc`, `.svf` e SDC; `syn/netlist/<id>/`, a netlist Verilog e o SDF.
- `CLOCK_PERIOD_NS` altera apenas o período do `ascon.sdc` (padrão 100 ns).
- `run_fm.sh` (`script/formality.tcl`) compara o RTL de `src/includes.sv` com a netlist usando o SVF da execução e exige zero pontos falhos ou não verificados.
- `run_fmax.sh` faz busca binária do período, com resolução de 0,1 ns, chamando `run_dc.sh` em cada ponto.
- `run_power.sh` (`script/power_dc.tcl`) lê o `.ddc` e o SAIF de `sim/run_gls_vcs.sh` e registra potência interna, de chaveamento, dinâmica, de fuga e a cobertura da anotação.
- `run_collect_ppa.sh` chama `tools/collect_ppa.py`, que lê as execuções de referência e gera `results/synthesis/ppa.csv` e as tabelas LaTeX de `results/synthesis/tabelas/`.

## Estado do desenvolvimento

A elaboração e as checagens FC dos dois topos continuam aprovadas com o SDC parametrizado. O mapeamento usa a SAED32 HVT `saed32hvt_ss0p75v125c`: a 100 ns, o `ascon` ocupa 13 470,9 µm² e o `ascon_aead128`, 34 898,3 µm², ambos com folga positiva e equivalência formal aprovada. As frequências máximas são 53,48 MHz e 79,37 MHz, com incerteza de cerca de ±0,5 ns no período. O [relatório PPA](../results/synthesis/etapa-ppa.md) registra área, timing, potência, energia e os limites da comparação.
