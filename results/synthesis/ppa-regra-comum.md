# Potência e energia com a regra comum de envio

A comparação usa 800 operações com os mesmos comprimentos de dados associados e texto claro e etiqueta de 16 bytes. Em cada interface, o testbench apresenta comandos e blocos no primeiro ciclo permitido. No `ascon`, os blocos intermediários de dados associados são apresentados com intervalo de sete ciclos, usando a latência fixa do núcleo. No `ascon_aead128`, o produtor já usa o handshake para aplicar cada item na primeira oportunidade.

As netlists de 100 ns são as mesmas da [síntese de referência](etapa-ppa.md), mapeadas no canto lento da biblioteca SAED32 HVT, a 0,75 V e 125 °C, e verificadas com Formality. Ambas passaram os 800 casos com atrasos SDF máximos e zero violações de temporização. A atividade anotada no Design Compiler cobre 100% das interconexões reportadas nos dois núcleos. A janela de cada transação vai da borda de aceitação da inicialização à subida de `end_tag_o` com atraso anotado. A energia por operação é o produto da potência estimada pela duração média dessas janelas.

## Resultados a 10 MHz

| Métrica | Ascon-128 v1.2 | Ascon-AEAD128 | AEAD128/v1.2 |
|---|---:|---:|---:|
| Latência média em RTL (ciclos) | 63,02 | 65,53 | 1,04× |
| Duração média na netlist (períodos) | 63,06 | 65,55 | 1,04× |
| Vazão de texto claro em regime (Mbit/s) | 80,00 | 98,46 | 1,23× |
| Vazão média de texto claro (Mbit/s) | 25,39 | 24,42 | 0,96× |
| Área de células (µm²) | 13 470,9 | 34 898,3 | 2,59× |
| Potência dinâmica (µW) | 43,85 | 75,08 | 1,71× |
| Potência de fuga (µW) | 71,52 | 258,44 | 3,61× |
| Potência total (µW) | 115,37 | 333,52 | 2,89× |
| Fração de fuga (%) | 62,0 | 77,5 | |
| Energia total por operação (pJ) | 727,6 | 2 186,2 | 3,00× |
| Energia dinâmica por operação (pJ) | 276,5 | 492,1 | 1,78× |
| Energia total por bit de texto claro (pJ/bit) | 4,55 | 13,66 | 3,00× |

O Design Compiler reportou conflitos de atividade em 2 546 objetos do v1.2 e em 3 644 do Ascon-AEAD128. A ferramenta usa a maior taxa registrada entre os objetos da mesma interconexão hierárquica. As estimativas correspondem à carga curta e às condições de síntese lógica acima. A [simulação de cargas longas](../simulation/latencia-longa.md) mede latência e vazão em RTL sob a mesma regra de envio.

## Verificação do ponto de 50 MHz

As duas netlists de 20 ns atenderam ao critério de setup no Design Compiler e passaram a equivalência formal com seus respectivos RTLs. Na simulação com atrasos SDF máximos e entradas aplicadas na descida do relógio, ambos os núcleos tiveram violações de setup. O Ascon-128 v1.2 passou 649 dos 800 casos. No Ascon-AEAD128, a simulação registrou valores desconhecidos em saídas de controle e foi interrompida por um handshake que excedeu o tempo limite. A estimativa de energia da comparação usa o ponto de 10 MHz, para o qual as duas netlists completaram a carga com saídas corretas.

O SDC mede o atraso de entrada de 1 ns em relação à borda de subida. O testbench aplica entradas 10 ns após essa borda na simulação a 50 MHz, deixando 10 ns até a subida seguinte. As duas condições oferecem orçamentos diferentes aos caminhos de entrada. As netlists de 20 ns também apresentam 7 e 10 violações de transição máxima na análise estática, respectivamente. A equivalência formal verifica a função lógica das netlists.

## Reprodução

O procedimento a seguir assume as execuções de síntese de 100 ns do [fluxo de referência](etapa-ppa.md) e a configuração local das variáveis `TARGET_DB` e `CELL_VERILOG`. No segundo comando, use o identificador GLS que o primeiro imprime.

```bash
GLS_TOPS=ascon DC_RUN_ASCON=ascon.dc.1q9KM1 ./sim/run_gls_common_vcs.sh
TOP_MODULE=ascon GLS_RUN=gls.7MmNB2 ./syn/run_power.sh
```

A execução `gls.7MmNB2` gerou a atividade do v1.2 com envio antecipado. O Ascon-AEAD128 usa a atividade de `gls.Z6eF7U`, cujo produtor já aplica a regra comum. As estimativas de potência são `ascon.power.WobbN1` e `ascon_aead128.power.GbruMF`, respectivamente. Os ciclos RTL vêm de `latency.jyl2CP`.

```bash
PYTHONDONTWRITEBYTECODE=1 python3 syn/tools/collect_ppa_common.py \
  --latency latency.jyl2CP \
  --scenario gls.7MmNB2 gls.Z6eF7U ascon.power.WobbN1 ascon_aead128.power.GbruMF \
  --out results/synthesis/ppa-regra-comum.csv
```

O coletor confere o modo de envio do v1.2, as janelas, os artefatos de síntese e a associação entre SAIF e potência. [Tabela CSV](ppa-regra-comum.csv).

A simulação a 50 MHz usa `GLS_CLOCK_PERIOD_NS=20`, `DC_RUN_ASCON=ascon.dc.KmqvN9` e `DC_RUN_AEAD128=ascon_aead128.dc.xyTWuT` no mesmo executor. Evidências em `sim/work/gls.cHVBEK/`. As execuções do Formality são `ascon.fm.LZlfFJ` e `ascon_aead128.fm.PmLxXE`, com 719 e 2 243 pontos aprovados, respectivamente.
