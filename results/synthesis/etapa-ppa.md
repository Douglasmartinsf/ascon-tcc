# Mapeamento tecnológico e métricas PPA

## Fluxo e biblioteca

Sem bibliotecas NDM para o Fusion Compiler, o mapeamento usa o Design
Compiler `X-2025.06-SP5` com a biblioteca SAED32 HVT
`saed32hvt_ss0p75v125c.db` (canto ss, 0,75 V, 125 °C; SHA-256
`1e38e242a8cb780f42fc6bb239c27c2d0218138cd7f86a0b1a7d4051b34f9f49`). A
biblioteca fica fora do repositório e entra por `TARGET_DB`; os modelos
Verilog das células, por `CELL_VERILOG`. Unidades: ns, fF, MΩ, V, µA.
1 GE corresponde à área da `NAND2X1_HVT`, 2,54144 µm². A área é de
células, com o modelo de fio `ForQA` da biblioteca em modo `enclosed`.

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

O Formality usou o SVF da própria execução DC, sem diretivas rejeitadas.
A simulação da netlist usou o canto máximo do SDF; os valores negativos de
hold e recovery foram zerados pelo VCS, o que torna as checagens mais
restritivas.

## Resultados

Os números abaixo vêm de `results/synthesis/ppa.csv`, gerado por
`./syn/run_collect_ppa.sh`. As tabelas LaTeX prontas estão em
`results/synthesis/tabelas/`.

| Métrica | v1.2 | AEAD128 | AEAD128/v1.2 |
|---|---|---|---|
| Área a 100 ns | 13 470,9 µm² (5 300 GE) | 34 898,3 µm² (13 732 GE) | 2,59× |
| Flip-flops (área sequencial) | 522 (27,6 %) | 1967 (40,1 %) | 3,77× |
| Área a 20 ns | 14 078,6 µm² (+4,5 %) | 34 822,3 µm² (−0,2 %) | 2,47× |
| Período mínimo e fmax | 18,7 ns, 53,48 MHz | 12,6 ns, 79,37 MHz | 1,48× |
| Área na fmax | 15 526,7 µm² (+15,3 %) | 39 505,4 µm² (+13,2 %) | 2,54× |
| Latência total média (800 pares) | 64,64 ciclos | 65,53 ciclos | 1,01× |
| Vazão em regime na fmax | 427,8 Mbit/s | 781,4 Mbit/s | 1,83× |
| Vazão em regime por área na fmax | 70,0 Mbit/s/kGE | 50,3 Mbit/s/kGE | 0,72× |
| Potência a 10 MHz: total / dinâmica / fuga | 110,22 / 40,31 / 69,91 µW | 333,63 / 75,16 / 258,47 µW | 3,03× / 1,86× / 3,70× |
| Energia por operação (janela da GLS): total / dinâmica | 778,5 / 284,7 pJ | 2219,6 / 500,0 pJ | 2,85× / 1,76× |
| Energia por bit de PT (janela da GLS) | 4,87 pJ/bit | 13,87 pJ/bit | 2,85× |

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

A busca binária com resolução de 0,1 ns sintetizou 9 pontos no v1.2 e 8
no AEAD128. Os vizinhos violados são 18,6 ns (WNS −0,0074 ns) e 12,5 ns
(WNS −0,0007 ns). O `compile_ultra` não é monotônico no período (por
exemplo, 18,8 ns fecha e 18,6 ns falha no v1.2), então a fmax tem
incerteza de cerca de ±0,5 ns: 52,1 a 54,9 MHz no v1.2 e 76,3 a 82,6 MHz
no AEAD128.

No v1.2, o caminho crítico na fmax sai do estado da FSM (`U0/Ep_reg_1_`)
e chega ao registrador de estado passando por xor_begin, pC, pS, pL e
xor_end, com 16 níveis lógicos: o controle está no caminho. No AEAD128,
o caminho fica dentro de uma rodada (`state_o_reg` → `state_o_reg`, 7
níveis), o que explica a fmax 48 % maior. A área cresce 13 a 15 % na
fmax; a 20 ns, período que os dois atendem, o crescimento é de +4,5 % e
−0,2 % (o negativo é ruído do compilador).

Cada topo tem 3 violações de max transition após o mapeamento, todas
pequenas (pior caso −0,09 ns, em uma net do controlador do AEAD128), sem
violações de capacitância.

### Latência e vazão

Ver [latencia.md](../simulation/latencia.md). No conjunto comum, a
latência média é praticamente igual: o AEAD128 gasta mais na
inicialização (15 contra 13 ciclos) e na finalização (18 contra 14), e
menos na fase de PT. A vantagem aparece em regime permanente (9,85 contra
8 bits/ciclo) e, sobretudo, pela fmax maior.

### Potência e energia

A potência foi estimada pelo DC (`report_power`, esforço alto) nas
netlists de 100 ns, com a atividade SAIF da simulação da netlist e o
clock de 100 ns. A carga é a mesma nos dois núcleos: os 800 pares (AD,
PT) do conjunto comum, com 13 200 bytes de AD e 16 000 de PT.

- A fuga domina a 10 MHz no canto ss/125 °C: 63 % no v1.2 e 78 % no
  AEAD128. Os registradores respondem por 233 dos 334 µW do AEAD128, e a
  rede de relógio custa 58,5 contra 15,5 µW (3,77×, a razão dos
  flip-flops). A potência de chaveamento do AEAD128 é menor (6,16 contra
  7,78 µW). Clock gating dos registradores ociosos é trabalho futuro.
- Energia por operação = potência × janela da GLS / 800. A janela do v1.2
  inclui o reset que o testbench aplica entre vetores (70,63 ciclos por
  operação, contra 64,64 no RTL); a do AEAD128 não tem reset entre
  operações (66,53 contra 65,53). A tabela de potência traz também a
  estimativa pelos ciclos do RTL × 100 ns, que remove esse efeito: 712,5
  contra 2 186,3 pJ por operação.
- A energia dinâmica por operação não depende da frequência; a parcela de
  fuga escala com o tempo de execução. Na fmax, com as netlists de 100 ns,
  a fuga por operação cairia para cerca de 84,5 pJ (v1.2) e 213,4 pJ
  (AEAD128), dando cerca de 345 contra 706 pJ por operação (≈ 2,05×). É
  uma extrapolação: as netlists na fmax são 13 a 15 % maiores.

## Limites

- Biblioteca acadêmica, canto lento e quente, HVT: os valores absolutos
  de frequência e de fuga são pessimistas. A comparação entre os núcleos
  é válida porque ambos usam a mesma biblioteca, o mesmo SDC e as mesmas
  opções.
- Síntese lógica com modelo de fio: sem posicionamento, roteamento,
  árvore de relógio nem parasitas extraídos.
- Sem PrimeTime: a potência é a estimativa do DC com SAIF, em um único
  canto. Formality, simulação da netlist e potência usam as netlists de
  100 ns, não as da fmax.
- O AEAD128 não implementa nonce masking nem decifração.

## Evidências e reprodução

| Etapa | Execução |
|---|---|
| Regressão v1.2 | `sim/work/active_v12.kNa8i1` |
| Suíte da etapa 6 | `sim/work/stage6_truncation.82eVAB` |
| FC (elaboração) | `syn/log/ascon.Cu70s2`, `syn/log/ascon_aead128.ctswf7` |
| DC a 100 ns | `syn/log/ascon.dc.NPMyt8`, `syn/log/ascon_aead128.dc.Z6bre3` |
| DC a 20 ns | `syn/log/ascon.dc.wArCxm`, `syn/log/ascon_aead128.dc.hBmcgX` |
| Fmax | `syn/log/ascon.fmax.oI9H59` (ponto `ascon.dc.Y6WSpd`), `syn/log/ascon_aead128.fmax.3DabSA` (ponto `ascon_aead128.dc.7YYK3W`) |
| Formality | `syn/log/ascon.fm.xUuUkz`, `syn/log/ascon_aead128.fm.LDYDmq` |
| Simulação da netlist e SAIF | `sim/work/gls.casZdZ` |
| Potência | `syn/log/ascon.power.jZGUPA`, `syn/log/ascon_aead128.power.mXPyw0` |
| Latência | `sim/work/latency.44DTS8` |

`results/synthesis/ppa_fontes.tsv` registra o SHA-256 de cada relatório
lido pelo coletor.

```bash
export TARGET_DB=<caminho>/saed32hvt_ss0p75v125c.db
export CELL_VERILOG=<caminho>/saed32nm_hvt.v
TOP_MODULE=ascon ./syn/run_dc.sh
TOP_MODULE=ascon_aead128 ./syn/run_dc.sh
TOP_MODULE=ascon DC_RUN=<ascon.dc.id> ./syn/run_fm.sh
TOP_MODULE=ascon DC_REFERENCE_RUN=<ascon.dc.id> ./syn/run_fmax.sh
DC_RUN_ASCON=<id> DC_RUN_AEAD128=<id> ./sim/run_gls_vcs.sh
TOP_MODULE=ascon DC_RUN=<id> SAIF=<arquivo> SAIF_INSTANCE=ascon_tb/dut ./syn/run_power.sh
./sim/run_latency.sh
./syn/run_collect_ppa.sh
```

Os IDs das execuções de referência estão no cabeçalho de
`syn/run_collect_ppa.sh`.
