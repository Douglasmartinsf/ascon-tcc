# Mapeamento tecnológico e métricas PPA

## Fluxo e biblioteca

Sem bibliotecas NDM para o Fusion Compiler, o mapeamento usa o Design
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

Os dois topos usam o mesmo `ascon.sdc` canônico e as mesmas opções:
`compile_ultra -no_autoungroup`, sem clock gating nem retiming. O SDC
passou a aceitar `CLOCK_PERIOD_NS`, que muda apenas o período (padrão
100 ns) e é usado só na varredura de frequência e no ponto comum de
20 ns. Como a unidade de capacitância é fF, a carga canônica de saída
vale 0,045 fF, igual nos dois topos.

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
| Anotação SAIF no DC | 100 % de nets, portas e pinos | 100 % de nets, portas e pinos |
| Conflitos de atividade no SAIF (PWR-19) | 2 546 | 3 644 |

O Formality usou o SVF da própria execução DC, sem diretivas rejeitadas.
A simulação da netlist usou o canto máximo do SDF; os valores negativos de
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
chamar a ferramenta (`syn/lib/dc_run.sh`). A simulação da netlist recusa
sínteses com período diferente dos 100 ns dos testbenches; a potência
recusa síntese de outro período, `.ddc` alterado ou SAIF de outra netlist;
o Formality recusa netlist ou SVF alterados. Nove casos desse tipo
terminaram com retorno 2 sem executar VCS, DC ou Formality.

## Resultados

Os números abaixo vêm de `results/synthesis/ppa.csv`, gerado por
`./syn/run_collect_ppa.sh`. As tabelas LaTeX prontas estão em
`results/synthesis/tabelas/`.

| Métrica | v1.2 | AEAD128 | AEAD128/v1.2 |
|---|---|---|---|
| Área a 100 ns | 13 470,9 µm² (5 300 GE) | 34 898,3 µm² (13 732 GE) | 2,59× |
| Flip-flops (área sequencial) | 522 (27,6 %) | 1967 (40,1 %) | 3,77× |
| Área a 20 ns | 14 078,6 µm² (+4,5 %) | 34 822,3 µm² (−0,2 %) | 2,47× |
| Menor período medido com WNS ≥ 0 (fmax) | 17,9 ns, 55,87 MHz | 12,2 ns, 81,97 MHz | 1,47× |
| Área nesse ponto | 16 726,7 µm² (+24,2 %) | 42 668,5 µm² (+22,3 %) | 2,55× |
| Latência total média (800 pares, testbench legado) | 64,64 ciclos | 65,53 ciclos | 1,01× |
| Latência total média (800 pares, regra comum) | 63,02 ciclos | 65,53 ciclos | 1,04× |
| Vazão em regime na fmax | 446,9 Mbit/s | 807,1 Mbit/s | 1,81× |
| Vazão em regime por área na fmax | 67,9 Mbit/s/kGE | 48,1 Mbit/s/kGE | 0,71× |
| Potência a 10 MHz: total / dinâmica / fuga | 113,36 / 41,88 / 71,49 µW | 333,52 / 75,08 / 258,44 µW | 2,94× / 1,79× / 3,62× |
| Energia por operação (janelas ativas): total / dinâmica | 733,3 / 270,9 pJ | 2186,2 / 492,1 pJ | 2,98× / 1,82× |
| Energia por bit de PT (janelas ativas) | 4,58 pJ/bit | 13,66 pJ/bit | 2,98× |

### Área

O AEAD128 instancia duas permutações completas: uma no datapath e outra
no inicializador dedicado. A rodada pC+pS+pL fica exatamente 2,00× maior,
e cada pS ocupa 2 635 µm² nos dois topos; a rodada em si não mudou. O
aumento vem principalmente dos registradores: quatro estados de 320 bits
(datapath, permutação do datapath, inicializador e sua permutação),
contra um no v1.2, mais a chave no inicializador e os registradores de
128 bits do controlador (dado, chave, ciphertext e tag; 537 flip-flops,
24 % da área). Compartilhar uma única permutação e um único estado entre
inicialização e datapath é a otimização mais evidente.

### Desempenho temporal

Critério: setup (WNS ≥ 0) na síntese lógica. O `compile_ultra` reotimiza
a lógica a cada período e não é monotônico, de modo que um período menor
pode fechar enquanto um maior viola. Por isso a "fmax" publicada é o
menor período **medido** que atende setup entre todos os pontos
sintetizados, e não um mínimo garantido. Não há faixa de incerteza: os
pontos medidos estão em `fmax.tsv` de cada busca.

A busca (`syn/run_fmax.sh`) começa por uma síntese sobre-restrita, na
metade do período estimado pela síntese de 100 ns. O atraso alcançado
nela (período − WNS) estima o limite por baixo: 17,5 ns no v1.2 e
12,1 ns no AEAD128. Em seguida vêm grades de 4 sínteses em paralelo, com
passo de 0,5 ns e depois de 0,1 ns, até não haver intervalo maior que
0,1 ns entre o menor período atendido e o maior violado abaixo dele.

| Período (ns) | v1.2: WNS (ns) | Período (ns) | AEAD128: WNS (ns) |
|---|---|---|---|
| 11,7 | −5,749 | 10,6 | −1,462 |
| 17,5 | −0,210 | 12,1 | −0,015 |
| 17,6 | −0,145 | **12,2** | **+0,0002** |
| 17,7 | −0,440 | 12,3 | −0,001 |
| 17,8 | −0,166 | 12,4 | −0,124 |
| **17,9** | **+0,0005** | 12,5 | −0,001 |
| 18,0 | +0,0002 | 12,6 | +0,001 |
| 18,5 | −0,004 | 13,1 | +0,002 |
| 19,0 | +0,00001 | 13,6 | +0,001 |

A não monotonicidade aparece nos dois núcleos:

- v1.2: 18,5 ns viola, enquanto 17,9, 18,0 e 19,0 ns fecham.
- AEAD128: 12,3 a 12,5 ns violam, enquanto 12,2 e 12,6 ns fecham.

Uma bisseção simples teria parado em 18,7 ns e 12,6 ns, como na primeira
versão deste fluxo. A razão de frequência entre os núcleos quase não muda
(1,48× antes, 1,47× agora).

No v1.2, o caminho crítico no ponto escolhido sai do estado da FSM
(`U0/Ep_reg_3_`), passa pelo multiplexador de entrada, xor_begin, pC, pS
e pL e chega ao registrador da tag (`U3/UTag`), com 17 níveis lógicos: o
controle está no caminho. No AEAD128, o caminho fica dentro de uma rodada
da permutação do inicializador (7 níveis), o que explica a fmax 47 %
maior.

A área cresce 22 a 24 % no ponto escolhido. A 20 ns, período que os dois
atendem, o crescimento é de +4,5 % e −0,2 % (o negativo é ruído do
compilador).

O mapeamento deixa violações de regras de projeto, que não entram no
critério de setup:

| Cenário | v1.2 | AEAD128 |
|---|---|---|
| Max transition a 100 ns | 3 nets, pior −0,12 ns | 3 nets, pior −0,09 ns |
| Max transition no ponto escolhido | 2 nets, pior −0,03 ns | 8 nets, pior −0,07 ns |
| Max capacitance no ponto escolhido | nenhuma | 2 nets, pior −10,41 fF |

No AEAD128, a pior net de capacitância é interna à permutação do
inicializador: 74,41 fF contra o limite de 64 fF. A síntese de 100 ns não
tem violações de capacitância.

### Latência e vazão

Ver [latencia.md](../simulation/latencia.md). Com a regra comum (cada
item apresentado o mais cedo possível no protocolo de cada topo), a
latência média é de 63,02 ciclos no v1.2 e 65,53 no AEAD128, cerca de
4 % a mais. Com o protocolo do testbench legado, o v1.2 sobe para 64,64
ciclos, e as médias ficam praticamente iguais. O AEAD128 gasta mais na
inicialização (15 contra 13 ciclos) e na finalização (18 contra 14), e
menos na fase de PT. A vantagem aparece em regime permanente (9,85 contra
8 bits/ciclo) e, sobretudo, pela fmax maior. As linhas desta seção que
vêm de `ppa.csv` usam a latência do testbench legado, a mesma do GLS.

### Potência e energia

A potência foi estimada pelo DC (`report_power`, esforço alto) nas
netlists de 100 ns, com a atividade SAIF da simulação da netlist e o
clock de 100 ns. A carga é a mesma nos dois núcleos: os 800 pares (AD,
PT) do conjunto comum, com 13 200 bytes de AD e 16 000 de PT.

- A fuga domina a 10 MHz no canto ss/125 °C: 63 % no v1.2 e 77 % no
  AEAD128. Os registradores respondem por 233 dos 334 µW do AEAD128, e a
  rede de relógio custa 58,5 contra 15,5 µW (3,77×, a razão dos
  flip-flops). A potência de chaveamento do AEAD128 é menor (6,14 contra
  8,26 µW). Clock gating dos registradores ociosos é trabalho futuro.
- O SAIF cobre só as janelas ativas de cada operação, da borda que aceita
  a inicialização até `end_tag_o`. Entre operações, a contagem fica
  suspensa, e a `DURATION` do SAIF é a soma das janelas. Assim, o reset
  que o testbench legado aplica entre vetores não entra na medida.
- As janelas são equivalentes nos dois núcleos e batem com o RTL: 64,69
  ciclos por operação no v1.2 (RTL: 64,64) e 65,55 no AEAD128 (RTL:
  65,53). A janela começa na mesma borda contada no RTL; a diferença vem
  do fim. Na netlist com SDF, `end_tag_o` sobe com o atraso de propagação
  após a borda de relógio, cerca de 4,9 ns no v1.2 e 2,0 ns no AEAD128 em
  média, e a janela termina nessa subida, entre bordas.
- O GLS e a potência usam o protocolo do testbench legado no v1.2, que
  espera `end_associate_o` entre blocos de AD. Com a regra comum de
  `latencia.md`, as operações do v1.2 seriam cerca de 2,5 % mais curtas;
  a energia correspondente exigiria nova simulação com SAIF.
- Energia por operação = potência × soma das janelas / 800. A versão
  anterior deste relatório trazia também uma estimativa pelos ciclos do
  RTL, que combinava potência medida com reset e tempo sem reset. Ela foi
  retirada.
- O DC relata conflitos de atividade (PWR-19): 2 546 no v1.2 e 3 644 no
  AEAD128. São objetos da mesma net hierárquica, como portas de submódulo
  e a net de cima, com taxas diferentes no SAIF. O DC usa a maior taxa, de
  modo que a potência dinâmica é uma estimativa conservadora nos dois
  núcleos.
- A energia dinâmica por operação não depende da frequência; a parcela de
  fuga escala com o tempo de execução. Com as netlists de 100 ns, a fuga
  por operação no ponto de fmax cairia para cerca de 82,7 pJ (v1.2) e
  206,6 pJ (AEAD128). Somando a energia dinâmica, ficam cerca de 354 contra
  699 pJ por operação (≈ 1,98×). É uma extrapolação, porque as netlists no
  ponto de fmax são 22 a 24 % maiores.

## Limites

- Biblioteca acadêmica, canto lento e quente, HVT: os valores absolutos
  de frequência e de fuga são pessimistas. A comparação entre os núcleos
  é válida porque ambos usam a mesma biblioteca, o mesmo SDC e as mesmas
  opções.
- Síntese lógica com modelo de fio: sem posicionamento, roteamento,
  árvore de relógio nem parasitas extraídos. Os modelos de fio do topo
  diferem entre os núcleos (16000 e 70000), por serem escolhidos pela área.
- A fmax é o menor período medido que atende setup, e não um mínimo
  garantido; as netlists dos pontos escolhidos ainda têm violações de
  transição e, no AEAD128, de capacitância.
- Sem PrimeTime: a potência é a estimativa do DC com SAIF, em um único
  canto. Formality, simulação da netlist e potência usam as netlists de
  100 ns, não as da fmax.
- O AEAD128 não implementa nonce masking nem decifração.

## Evidências e reprodução

Todas as execuções abaixo vêm de um único fluxo, `syn/log/ppa.JQFXwx`,
cujo `runs.tsv` lista os IDs. O fluxo foi executado com as verificações de
hash e de período nas etapas. Todas as métricas reproduziram as das
execuções anteriores, inclusive os pontos da busca de fmax; só a quarta
casa decimal da fuga do AEAD128 mudou (258,4431 µW), porque o coletor passou
a ler o valor do `power.rpt` e não do `status.tsv` arredondado.

| Etapa | Execução |
|---|---|
| Regressão v1.2 | `sim/work/active_v12.kNa8i1` |
| Suíte da etapa 6 | `sim/work/stage6_truncation.82eVAB` |
| FC (elaboração) | `syn/log/ascon.Cu70s2`, `syn/log/ascon_aead128.ctswf7` |
| DC a 100 ns | `syn/log/ascon.dc.1q9KM1`, `syn/log/ascon_aead128.dc.KIpjgJ` |
| DC a 20 ns | `syn/log/ascon.dc.KmqvN9`, `syn/log/ascon_aead128.dc.xyTWuT` |
| Fmax | `syn/log/ascon.fmax.UGaR39` (ponto `ascon.dc.4a67sK`), `syn/log/ascon_aead128.fmax.z022vm` (ponto `ascon_aead128.dc.hjsdiQ`) |
| Formality | `syn/log/ascon.fm.gh80X1`, `syn/log/ascon_aead128.fm.y3oiWp` |
| Simulação da netlist e SAIF | `sim/work/gls.Z6eF7U` |
| Potência | `syn/log/ascon.power.2uHCFB`, `syn/log/ascon_aead128.power.GbruMF` |
| Latência | `sim/work/latency.NC23Il` |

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
4. a simulação das netlists de 100 ns;
5. a potência;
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
