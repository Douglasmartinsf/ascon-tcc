# Potência e energia com a regra comum de envio

A comparação usa 800 operações com os mesmos comprimentos de dados associados e texto claro e etiqueta de 16 bytes. Em cada interface, o testbench apresenta comandos e blocos no primeiro ciclo permitido. No `ascon`, os blocos intermediários de dados associados são apresentados com intervalo de sete ciclos, usando a latência fixa do núcleo. No `ascon_aead128`, o produtor já usa o handshake para aplicar cada item na primeira oportunidade.

As netlists de 100 ns são as mesmas da [síntese de referência](etapa-ppa.md), mapeadas no canto lento da biblioteca SAED32 HVT, a 0,75 V e 125 °C, e verificadas com Formality. Ambas passaram os 800 casos com atrasos SDF máximos e zero violações de temporização. As sínteses usam carga de saída de 45 fF, e a simulação usa o SDF convertido por `sim/tools/sdf_cond.py`. A atividade anotada no Design Compiler cobre 96,19% das interconexões do v1.2 e 100% das do Ascon-AEAD128. A janela de cada transação vai da borda de aceitação da inicialização à subida de `end_tag_o` com atraso anotado. A energia por operação é o produto da potência estimada pela duração média dessas janelas.

## Resultados a 10 MHz

| Métrica | Ascon-128 v1.2 | Ascon-AEAD128 | AEAD128/v1.2 |
|---|---:|---:|---:|
| Latência média em RTL (ciclos) | 63,02 | 65,53 | 1,04× |
| Duração média na netlist (períodos) | 63,07 | 65,55 | 1,04× |
| Vazão de texto claro em regime (Mbit/s) | 80,00 | 98,46 | 1,23× |
| Vazão média de texto claro (Mbit/s) | 25,39 | 24,42 | 0,96× |
| Área de células (µm²) | 14 080,6 | 35 776,1 | 2,54× |
| Potência dinâmica (µW) | 44,07 | 75,78 | 1,72× |
| Potência de fuga (µW) | 77,30 | 266,33 | 3,45× |
| Potência total (µW) | 121,37 | 342,11 | 2,82× |
| Fração de fuga (%) | 63,7 | 77,8 | |
| Energia total por operação (pJ) | 765,5 | 2 242,4 | 2,93× |
| Energia dinâmica por operação (pJ) | 277,9 | 496,7 | 1,79× |
| Energia total por bit de texto claro (pJ/bit) | 4,78 | 14,02 | 2,93× |

O Design Compiler reportou conflitos de atividade em 2 739 objetos do v1.2 e em 3 777 do Ascon-AEAD128. A ferramenta usa a maior taxa registrada entre os objetos da mesma interconexão hierárquica. As estimativas correspondem à carga curta e às condições de síntese lógica acima. A [simulação de cargas longas](../simulation/latencia-longa.md) mede latência e vazão em RTL sob a mesma regra de envio.

## Verificação do ponto de 50 MHz

As duas netlists de 20 ns atenderam ao critério de setup no Design Compiler e passaram a equivalência formal com seus respectivos RTLs. Com entradas aplicadas 1 ns após a subida do relógio, como no SDC, ambas completaram as 800 operações com atrasos SDF máximos e sem violações.

Com entradas na descida, o v1.2 também passou os 800 casos. O Ascon-AEAD128 registrou 111 violações de setup e excedeu o tempo de espera na primeira operação. O SDC reserva 1 ns para o atraso de entrada, e a aplicação na descida consome 10 dos 20 ns do período. O detalhamento está no [ensaio de estímulo](../revisao-caps-5-6/gls-estimulo-sdc.md).

As netlists de 20 ns apresentam 3 e 11 violações de transição máxima na análise estática, respectivamente, e a do Ascon-AEAD128 tem 2 de capacitância máxima. A equivalência formal verifica a função lógica das netlists. As energias a 50 MHz estão no [ensaio por frequência](../revisao-caps-5-6/energia-frequencia.md).

## Reprodução

O procedimento a seguir assume as execuções de síntese de 100 ns do [fluxo de referência](etapa-ppa.md) e a configuração local das variáveis `TARGET_DB` e `CELL_VERILOG`. No segundo comando, use o identificador GLS que o primeiro imprime.

```bash
GLS_TOPS=ascon DC_RUN_ASCON=ascon.dc.VFdmo9 ./sim/run_gls_common_vcs.sh
TOP_MODULE=ascon GLS_RUN=gls.sPxF6G ./syn/run_power.sh
```

A execução `gls.sPxF6G` gerou a atividade do v1.2 com envio antecipado. O Ascon-AEAD128 usa a atividade de `gls.kLhg1H`, cujo produtor já aplica a regra comum. As estimativas de potência são `ascon.power.lJ2MBb` e `ascon_aead128.power.aeLBG0`, respectivamente. Os ciclos RTL vêm de `latency.9btQwj`.

```bash
PYTHONDONTWRITEBYTECODE=1 python3 syn/tools/collect_ppa_common.py \
  --latency latency.9btQwj \
  --scenario gls.sPxF6G gls.kLhg1H ascon.power.lJ2MBb ascon_aead128.power.aeLBG0 \
  --out results/synthesis/ppa-regra-comum.csv
```

O coletor confere o modo de envio do v1.2, as janelas, os artefatos de síntese e a associação entre SAIF e potência. [Tabela CSV](ppa-regra-comum.csv).

A simulação a 50 MHz usa `GLS_CLOCK_PERIOD_NS=20`, `DC_RUN_ASCON=ascon.dc.z3vVFK` e `DC_RUN_AEAD128=ascon_aead128.dc.T9cQeu` no mesmo executor. As evidências são `gls.BwkP3t`, com `GLS_STIMULUS=sdc`, e `gls.nXAZDL`, com entradas na descida, em `sim/work/`. As execuções do Formality são `ascon.fm.1AaRrz` e `ascon_aead128.fm.M281o9`, com 719 e 2 243 pontos aprovados, respectivamente.
