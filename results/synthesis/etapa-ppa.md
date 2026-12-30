# Mapeamento tecnológico e métricas PPA

## Revisão de dezembro de 2026

Os resultados deste relatório substituem os da versão v1.0.0. Duas
configurações foram corrigidas, e o fluxo foi refeito:

1. **Carga de saída.** O SDC original de ASCON_SPI define 0,045 pF. O valor
   0,045 tinha sido mantido com a SAED32, cuja unidade é fF, o que resultava
   em uma carga mil vezes menor. O `ascon.sdc` agora usa 45 fF.
2. **Anotação do SDF.** O DC descreve os arcos de XOR, MUX e somadores por
   borda da entrada, e os modelos Verilog da biblioteca usam caminhos
   condicionais ao estado. O VCS aplicava o último valor lido às duas bordas,
   sem aviso. `sim/tools/sdf_cond.py`, chamado por `sim/run_gls_vcs.sh`,
   converte esses arcos.

| Métrica | v1.0.0 (v1.2 / AEAD128) | Atual (v1.2 / AEAD128) |
|---|---|---|
| Área a 100 ns (µm²) | 13 470,9 / 34 898,3 | 14 080,6 / 35 776,1 |
| Menor período com WNS ≥ 0 (ns) | 17,9 / 12,2 | 18,0 / 12,5 |
| Simulação da netlist no menor período | 0/800 / 0/800 | 800/800 / 800/800 |
| Energia por operação a 10 MHz (pJ) | 727,6 / 2186,2 | 765,5 / 2242,4 |

A configuração anterior foi reexecutada antes da correção e reproduziu os
valores publicados, salvo uma variante do v1.2 a 20 ns com limite de
transição: 256/800 no registro antigo, interrompido por tempo de espera, e
800/800 na repetição. O RTL e as latências não mudaram.

## Fluxo e biblioteca

O Fusion Compiler é usado só na elaboração. O mapeamento usa o Design
Compiler `X-2025.06-SP5` com a biblioteca SAED32 HVT
`saed32hvt_ss0p75v125c.db` (canto ss, 0,75 V, 125 °C; SHA-256
`1e38e242a8cb780f42fc6bb239c27c2d0218138cd7f86a0b1a7d4051b34f9f49`). A
biblioteca fica fora do repositório e entra por `TARGET_DB`; os modelos
Verilog das células, por `CELL_VERILOG`. Unidades: ns, fF, MΩ, V, µA.
1 GE corresponde à área da `NAND2X1_HVT`, 2,54144 µm². A área é de
células. Os modelos de fio são escolhidos pelo DC conforme a área de cada
bloco, em modo `enclosed`: 16000 no topo do v1.2 e 70000 no topo do
AEAD128 (35000 no controlador, 16000 no inicializador e nas permutações),
com modelos menores, até `ForQA`, nos submódulos pequenos. Os modelos de
fio são estimativas estatísticas, e os dois topos não usam o mesmo modelo
de topo, o que entra nos limites da comparação.

A equivalência formal usa Formality `X-2025.06-SP5`. A simulação RTL e
GLS usa VCS `X-2025.06-SP2-5_Full64`.

Os dois topos usam o mesmo `ascon.sdc` canônico e as mesmas opções:
`compile_ultra -no_autoungroup`, sem clock gating nem retiming. O SDC
passou a aceitar `CLOCK_PERIOD_NS`, que muda apenas o período (padrão
100 ns) e é usado só na varredura de frequência e no ponto comum de
20 ns. A carga canônica de saída é de 45 fF, igual nos dois topos.

O RTL medido é o estado congelado após a etapa 6, com truncamento e sem
nonce masking; o manifesto [etapa-ppa.sha256](etapa-ppa.sha256) registra
as fontes.

## Verificação do RTL congelado e da netlist

| Verificação | ascon (v1.2) | ascon_aead128 |
|---|---|---|
| Regressão RTL | 800/800 vetores | Suíte cumulativa da etapa 6 aprovada |
| Elaboração FC com o SDC parametrizado | PASS | PASS |
| Formality, RTL × netlist de 100 ns | 719 pontos aprovados, 0 falhos, 0 não verificados | 2243 pontos aprovados, 0 falhos, 0 não verificados |
| Simulação da netlist com SDF (máx.) a 100 ns | 800/800, 0 violações de timing | 800/800 contra a referência C, 0 violações |
| Anotação SAIF no DC | 96,19 % das nets | 100 % das nets |
| Conflitos de atividade no SAIF (PWR-19) | 2 739 | 3 777 |

O Formality usou o SVF da própria execução DC, sem diretivas rejeitadas.
A simulação da netlist usou o canto máximo do SDF, com os arcos por borda
convertidos por `sim/tools/sdf_cond.py`; os valores negativos de
hold e recovery foram zerados pelo VCS, o que torna as checagens mais
restritivas.

O coletor (`syn/tools/collect_ppa.py`) só grava as métricas depois de
validar todas as execuções. Ele exige:

- o marcador PASS de cada ferramenta;
- o período esperado em cada cenário (100 ns, 20 ns e o ponto escolhido
  da busca);
- setup atendido em todos os cenários;
- o mesmo SHA-256 da biblioteca no DC, no Formality e na potência;
- Formality com verificação concluída e sem pontos falhos, não verificados
  ou abortados;
- simulação da netlist sem falhas nem violações de temporização;
- potência calculada com o mesmo SAIF que a simulação registrou (hash,
  instância, duração e período) e anotação de pelo menos 95 %;
- netlist, SDF, `.ddc` e SVF com o SHA-256 registrado pela síntese, e
  Formality, simulação e potência feitos sobre esses mesmos arquivos;
- potência lida do próprio `power.rpt`, com interna, chaveamento e fuga
  fechando com os totais do relatório; o `status.tsv` só é conferido
  contra ele.

Execuções com um único defeito injetado em cada um desses itens foram
rejeitadas sem gravar saída (19 casos, incluindo a potência dinâmica
editada no `status.tsv`).

As etapas que consomem uma síntese aplicam as mesmas verificações antes de
chamar a ferramenta (`syn/lib/dc_run.sh`). A simulação da netlist exige
o mesmo período na síntese e no relógio dos testbenches. A potência
recusa síntese de outro período, `.ddc` alterado ou SAIF de outra netlist;
o Formality recusa netlist ou SVF alterados. Nove casos desse tipo
terminaram com retorno 2 sem executar VCS, DC ou Formality.

## Resultados

Os números abaixo vêm de `results/synthesis/ppa.csv`, gerado por
`PPA_COMMON_RULE=1 ./syn/run_collect_ppa.sh`. As tabelas LaTeX prontas estão em
`results/synthesis/tabelas/`.

| Métrica | v1.2 | AEAD128 | AEAD128/v1.2 |
|---|---|---|---|
| Área a 100 ns | 14 080,6 µm² (5 540 GE) | 35 776,1 µm² (14 077 GE) | 2,54× |
| Flip-flops (área sequencial) | 522 (26,4 %) | 1967 (39,1 %) | 3,77× |
| Área a 20 ns | 14 660,0 µm² (+4,1 %) | 35 673,4 µm² (−0,3 %) | 2,43× |
| Menor período medido com WNS ≥ 0 (fmax) | 18,0 ns, 55,56 MHz | 12,5 ns, 80,00 MHz | 1,44× |
| Área nesse ponto | 17 719,4 µm² (+25,8 %) | 40 525,5 µm² (+13,3 %) | 2,29× |
| Latência total média (800 pares, testbench legado) | 64,64 ciclos | 65,53 ciclos | 1,01× |
| Latência total média (800 pares, regra comum) | 63,02 ciclos | 65,53 ciclos | 1,04× |
| Vazão em regime na fmax | 444,4 Mbit/s | 787,7 Mbit/s | 1,77× |
| Vazão em regime por área na fmax | 63,7 Mbit/s/kGE | 49,4 Mbit/s/kGE | 0,77× |
| Potência a 10 MHz: total / dinâmica / fuga | 121,37 / 44,07 / 77,30 µW | 342,11 / 75,78 / 266,33 µW | 2,82× / 1,72× / 3,45× |
| Energia por operação (janelas ativas): total / dinâmica | 765,5 / 277,9 pJ | 2242,4 / 496,7 pJ | 2,93× / 1,79× |
| Energia por bit de PT (janelas ativas) | 4,78 pJ/bit | 14,02 pJ/bit | 2,93× |

### Área

O AEAD128 instancia duas permutações completas: uma no datapath e outra
no inicializador dedicado. A soma de pC, pS e pL é 2,00× a do v1.2,
e cada pS ocupa 2 635 µm² nos dois topos; a rodada em si não mudou. O
aumento vem principalmente dos registradores: quatro estados de 320 bits
(datapath, permutação do datapath, inicializador e sua permutação),
contra um no v1.2, mais a chave no inicializador e os registradores de
128 bits do controlador (dado, chave, ciphertext e tag; 537 flip-flops,
24 % da área). Compartilhar uma única permutação e um único estado entre
inicialização e datapath é uma otimização possível; o efeito líquido depende
da síntese dessa variante.

### Desempenho temporal

Critério: setup (WNS ≥ 0) na síntese lógica. O `compile_ultra` reotimiza
a lógica a cada período e não é monotônico, de modo que um período menor
pode fechar enquanto um maior viola. Por isso a "fmax" publicada é o
menor período **medido** que atende setup entre todos os pontos
sintetizados, e não um mínimo garantido. Não há faixa de incerteza: os
pontos medidos estão em `fmax.tsv` de cada busca.

A busca (`syn/run_fmax.sh`) começa por uma síntese sobre-restrita, na
metade do período estimado pela síntese de 100 ns. O atraso alcançado
nela (período − WNS) serve de ponto de partida: 18,0 ns no v1.2 e
11,9 ns no AEAD128. Em seguida vêm grades de 4 sínteses em paralelo, com
passo de 0,5 ns e depois de 0,1 ns, até não haver intervalo maior que
0,1 ns entre o menor período atendido e o maior violado abaixo dele.

| Período (ns) | v1.2: WNS (ns) | Período (ns) | AEAD128: WNS (ns) |
|---|---|---|---|
| 12,1 | −5,885 | 10,4 | −1,532 |
| 16,0 | −1,904 | 12,0 | −0,003 |
| 16,5 | −1,034 | 12,1 | −0,0004 |
| 17,0 | −0,731 | 12,2 | −0,008 |
| 17,5 | −0,454 | 12,3 | −0,078 |
| 17,6 | −0,163 | 12,4 | −0,031 |
| 17,7 | −0,100 | **12,5** | **+0,0002** |
| 17,8 | −0,234 | 13,0 | +0,0003 |
| 17,9 | −0,167 | 13,5 | +0,0001 |
| **18,0** | **+0,0001** | | |
| 18,5 | +0,00002 | | |
| 19,0 | +0,0006 | | |
| 19,5 | +0,0001 | | |

A folga não é monotônica: no v1.2, passa de −0,100 ns a 17,7 ns para
−0,234 ns a 17,8 ns; no AEAD128, de −0,0004 ns a 12,1 ns para −0,078 ns a
12,3 ns. Nesta busca, todos os pontos acima do menor período aprovado também
atenderam setup.

No v1.2, o caminho crítico no ponto escolhido sai do estado da FSM
(`U0/Ep_reg_1_`) e chega ao registrador de estado
(`U3/state_register_instance`), com 16 níveis lógicos: o controle está no
caminho. No AEAD128, o caminho fica dentro de uma rodada da permutação do
inicializador (9 níveis), o que é coerente com a frequência 44 % maior.

A área no ponto escolhido cresce 25,8 % no v1.2 e 13,3 % no AEAD128. A 20 ns,
período que os dois atendem, a variação é de +4,1 % e −0,3 %.

As netlists dos menores períodos completaram as 800 operações na simulação
com SDF, sem violações, com entradas aplicadas 1 ns após a subida do relógio.
A 20 ns, os dois núcleos também passam nessa condição; com entradas na
descida, o AEAD128 reprova. Ver o
[ensaio de estímulo](../revisao-caps-5-6/gls-estimulo-sdc.md).

O mapeamento deixa violações de regras de projeto, que não entram no
critério de setup:

| Cenário | v1.2 | AEAD128 |
|---|---|---|
| Max transition a 100 ns | 7 nets, pior −0,26 ns | 5 nets, pior −0,09 ns |
| Max transition a 20 ns | 3 nets, pior −0,09 ns | 11 nets, pior −0,83 ns |
| Max transition no ponto escolhido | nenhuma | 22 nets, pior −0,32 ns |
| Max capacitance a 20 ns | nenhuma | 2 nets, pior −71,38 fF |

As sínteses de 100 ns e dos pontos escolhidos não têm violações de
capacitância.

### Latência e vazão

Ver [latencia.md](../simulation/latencia.md). Com a regra comum (cada
item apresentado o mais cedo possível no protocolo de cada topo), a
latência média é de 63,02 ciclos no v1.2 e 65,53 no AEAD128, cerca de
4 % a mais. Com o protocolo do testbench legado, o v1.2 sobe para 64,64
ciclos, e as médias ficam praticamente iguais. O AEAD128 gasta mais na
inicialização (15 contra 13 ciclos) e na finalização (18 contra 14), e
menos na fase de PT. A vantagem aparece em regime permanente (9,85 contra
8 bits/ciclo). A vazão na frequência de menor período é uma projeção que
usa o resultado de setup da síntese lógica. A latência e o SAIF publicados
em `ppa.csv` usam a regra comum de envio.

### Potência e energia

A potência foi estimada pelo DC (`report_power`, esforço alto) nas
netlists de 100 ns, com a atividade SAIF da simulação da netlist e o
clock de 100 ns. A carga é a mesma nos dois núcleos: os 800 pares (AD,
PT) do conjunto comum, com 13 200 bytes de AD e 16 000 de PT.

- A fuga domina a 10 MHz no canto ss/125 °C: 64 % no v1.2 e 78 % no
  AEAD128. Os registradores respondem por 233 dos 342 µW do AEAD128, e a
  rede de relógio custa 58,5 contra 15,5 µW (3,77×, a razão dos
  flip-flops). A potência de chaveamento do AEAD128 é menor (6,63 contra
  9,34 µW). Clock gating dos registradores ociosos é trabalho futuro.
- O SAIF cobre só as janelas ativas de cada operação, da borda que aceita
  a inicialização até `end_tag_o`. Entre operações, a contagem fica
  suspensa, e a `DURATION` do SAIF é a soma das janelas. Assim, o reset
  que o testbench legado aplica entre vetores não entra na medida.
- As janelas seguem a mesma definição nos dois núcleos: 63,07
  ciclos por operação no v1.2 (RTL: 63,02) e 65,55 no AEAD128 (RTL:
  65,53). A janela começa na mesma borda contada no RTL; a diferença vem
  do fim. Na netlist com SDF, `end_tag_o` sobe com o atraso de propagação
  após a borda de relógio, cerca de 5,5 ns no v1.2 e 1,8 ns no AEAD128 em
  média, e a janela termina nessa subida, entre bordas.
- A GLS de referência do v1.2 usa intervalo fixo de sete ciclos entre
  blocos intermediários de DA. A política anterior esperava o sinal de
  conclusão e produziu 64,69 ciclos por operação nas janelas SAIF.
- Energia por operação = potência × soma das janelas / 800. A versão
  anterior deste relatório trazia também uma estimativa pelos ciclos do
  RTL, que combinava potência medida com reset e tempo sem reset. Ela foi
  retirada.
- O DC relata conflitos de atividade (PWR-19): 2 739 no v1.2 e 3 777 no
  AEAD128. São objetos da mesma net hierárquica, como portas de submódulo
  e a net de cima, com taxas diferentes no SAIF. O DC usa a maior taxa; o
  efeito dessa convenção sobre a razão entre os núcleos não foi determinado.
- A frequência altera a duração da operação e, portanto, a energia de
  fuga. As estimativas por frequência e perfil de carga estão nos
  [ensaios complementares](../revisao-caps-5-6/RESUMO.md).

## Limites

- Biblioteca acadêmica, canto lento e quente, HVT: os valores absolutos
  de frequência e de fuga são pessimistas. A comparação entre os núcleos
  é válida porque ambos usam a mesma biblioteca, o mesmo SDC e as mesmas
  opções.
- Síntese lógica com modelo de fio: sem posicionamento, roteamento,
  árvore de relógio nem parasitas extraídos. Os modelos de fio do topo
  diferem entre os núcleos (16000 e 70000), por serem escolhidos pela área.
- A fmax é o menor período medido que atende setup, e não um mínimo
  garantido; a netlist do AEAD128 no ponto escolhido ainda tem violações de
  transição.
- Sem PrimeTime: a potência é a estimativa do DC com SAIF, em um único
  canto. O Formality cobre as netlists de 100 e 20 ns, não as dos menores
  períodos.
- O AEAD128 não implementa nonce masking nem decifração.

## Evidências e reprodução

As execuções abaixo foram feitas em 29 de dezembro de 2026, em uma cópia
isolada do repositório com o mesmo RTL e os mesmos scripts. As etapas são as
de `run_ppa_flow.sh`, chamadas individualmente, com a GLS e a potência do v1.2
pela regra comum (`run_gls_common_vcs.sh`). As regressões RTL foram executadas
antes da troca do SDC, que não afeta o RTL.

| Etapa | Execução |
|---|---|
| Regressão v1.2 | `sim/work/active_v12.VuTolq` |
| Suíte da etapa 6 | `sim/work/stage6_truncation.O3yZAb` |
| FC (elaboração) | `syn/log/ascon.uqkiqY`, `syn/log/ascon_aead128.gJlQYj` |
| DC a 100 ns | `syn/log/ascon.dc.VFdmo9`, `syn/log/ascon_aead128.dc.Eiq2d8` |
| DC a 20 ns | `syn/log/ascon.dc.z3vVFK`, `syn/log/ascon_aead128.dc.T9cQeu` |
| Fmax | `syn/log/ascon.fmax.Qunki4` (ponto `ascon.dc.k41JbQ`), `syn/log/ascon_aead128.fmax.3oePun` (ponto `ascon_aead128.dc.fiRHL2`) |
| Formality a 100 ns | `syn/log/ascon.fm.2q5KUj`, `syn/log/ascon_aead128.fm.2tjwLD` |
| Formality a 20 ns | `syn/log/ascon.fm.1AaRrz`, `syn/log/ascon_aead128.fm.M281o9` |
| Simulação da netlist e SAIF | `sim/work/gls.sPxF6G` (v1.2), `sim/work/gls.kLhg1H` (AEAD128) |
| Potência | `syn/log/ascon.power.lJ2MBb`, `syn/log/ascon_aead128.power.aeLBG0` |
| Latência | `sim/work/latency.9btQwj` |

Os pontos das buscas estão em [busca-ascon.csv](busca-ascon.csv) e
[busca-ascon_aead128.csv](busca-ascon_aead128.csv).

`results/synthesis/ppa_fontes.tsv` registra o SHA-256 de cada relatório e
artefato (netlist, SDF, `.ddc` e SVF) lido pelo coletor. Esses diretórios não são versionados. Para reproduzir
tudo a partir de um checkout, nos dois topos:

```bash
export TARGET_DB=<caminho>/saed32hvt_ss0p75v125c.db
export CELL_VERILOG=<caminho>/saed32nm_hvt.v
./syn/run_ppa_flow.sh            # FMAX_JOBS=4 por topo; ~35 min
```

O fluxo executa, nesta ordem:

1. a latência;
2. as sínteses de 100 ns dos dois topos;
3. a busca de fmax dos dois topos em background, enquanto rodam as
   sínteses de 20 ns e o Formality;
4. a simulação das netlists de 100 ns, repetida no v1.2 com a regra comum de envio;
5. a potência, com a atividade da regra comum;
6. a coleta, com os IDs novos registrados em `syn/log/ppa.<id>/runs.tsv`.

As etapas avulsas são:

```bash
TOP_MODULE=<topo> ./syn/run_dc.sh                        # 100 ns
TOP_MODULE=<topo> CLOCK_PERIOD_NS=20 ./syn/run_dc.sh     # 20 ns
TOP_MODULE=<topo> DC_RUN=<topo>.dc.<id> ./syn/run_fm.sh
TOP_MODULE=<topo> DC_REFERENCE_RUN=<topo>.dc.<id> ./syn/run_fmax.sh
DC_RUN_ASCON=<id> DC_RUN_AEAD128=<id> ./sim/run_gls_vcs.sh
TOP_MODULE=<topo> GLS_RUN=gls.<id> ./syn/run_power.sh
./sim/run_latency.sh
./syn/run_collect_ppa.sh         # IDs de referência acima
```
