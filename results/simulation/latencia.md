# Latência e vazão em simulação RTL

## Metodologia

A latência é medida nas portas de cada núcleo, da aceitação da
inicialização até a primeira subida de `end_tag_o` da operação. No
`ascon` (v1.2), o início é a transição `idle→conf_init` da FSM, observada
hierarquicamente em `dut.U0.Ep`, porque o legado não expõe `init_ready`.
No `ascon_aead128`, o início é a borda com `init_i` e `init_ready_o`
ativos, e o testbench é caixa-preta.

Os dois núcleos processam os mesmos 800 pares de comprimentos, em bytes
sem preenchimento, extraídos de `sim/test_vectors.sv`: AD de 1 a 32 bytes
e PT de 8 a 32 bytes, com chave 00..0F, nonce 10..1F, AD `0x30+i` e PT
`0x20+i`. O legado recebe blocos de 64 bits já preenchidos pelo host,
segundo o protocolo de `sim/tb/ascon_tb.sv`; o AEAD128 preenche
internamente. Ele é dirigido sem pausas, com tag de 16 bytes, e cada
item é apresentado na descida seguinte à aceitação do anterior. O legado
não aceita AD vazio nem PT menor que 8 bytes, o que delimita o conjunto
comum.

O legado é medido em dois modos. No modo do testbench original, cada
bloco espera o sinal de conclusão da fase. No modo de regra comum
(`+EAGER_AD`), cada item é apresentado no primeiro ciclo em que a FSM pode
aceitá-lo, como no AEAD128: os blocos de AD após o primeiro são
apresentados no ciclo em que a FSM está em `end_da`, 7 descidas após o
bloco anterior, e a FSM segue `end_da→conf_da` sem passar por `idle_da`.
O produtor usa só a latência fixa do legado; o testbench observa `dut.U0.Ep`
apenas para conferir que o atalho foi usado em todos os blocos
intermediários. As demais transições do legado não têm atalho: `end_init`,
`end_cipher` e o último `end_da` passam sempre por um estado de espera,
que o testbench original já atende no menor tempo.

Ciphertext e tag são conferidos nos dois núcleos e nos dois modos: no legado, como no
testbench original; no AEAD128, contra a referência C fixada
(`sim/reference/ascon-c.rev`).

## Resultados

`./sim/run_latency.sh` terminou com retorno **0**, com todas as etapas
aprovadas (reference, v12, v12_eager, aead128, grid, table). O modo do
testbench original reproduz byte a byte a medição anterior
(`latency_v12.txt` com o mesmo SHA-256).

| Ciclos (800 pares) | v1.2 original mín/méd/máx | v1.2 regra comum | AEAD128 mín/méd/máx |
|---|---|---|---|
| Total | 43 / 64,64 / 99 | 43 / 63,02 / 95 | 49 / 65,53 / 99 |
| Inicialização | 13 | 13 | 15 |
| AD | 8 / 21,00 / 40 | 8 / 19,38 / 36 | 14 / 21,25 / 39 |
| PT | 8 / 16,64 / 32 | 8 / 16,64 / 32 | 2 / 11,28 / 27 |
| Finalização | 14 | 14 | 18 |

- Modelo fechado, confirmado em todos os casos (`MODEL_MISMATCHES: 0`):
  - v1.2, testbench original: total = 19 + 8 × (blocos AD preenchidos +
    blocos PT preenchidos).
  - v1.2, regra comum: total = 20 + 7 × blocos AD + 8 × blocos PT; cada
    bloco de AD após o primeiro custa 7 ciclos em vez de 8.
  - AEAD128: total = 15 + AD + PT + 18. No AD, cada bloco cheio sem last
    custa 13 ciclos, o último parcial 14, o último cheio 26 e o AD vazio 2.
    No PT, cada bloco cheio sem last custa 13, o último parcial 2, o último
    cheio 14 e o PT vazio 2.
- Regra comum: razão AEAD128/v1.2 no total de 0,94 a 1,22; média de 63,02
  contra 65,53 ciclos (AEAD128 4,0 % mais lento). O AEAD128 é mais rápido
  em 264 pares, empata em 16 e é mais lento em 520.
- Testbench original: razão AEAD128/v1.2 de 0,90 a 1,22 (v1.2/AEAD128 de
  0,82 a 1,11, média 0,98). O AEAD128 é mais rápido em 304 pares, empata
  em 113 e é mais lento em 383. A espera por `end_associate_o` custa ao
  legado 1,63 ciclo por operação em média.
- Vazão em regime permanente de PT: 64/8 = 8 bits/ciclo no v1.2 e 128/13
  ≈ 9,85 bits/ciclo no AEAD128. No AD com a regra comum, o v1.2 faz 64/7 ≈
  9,14 bits/ciclo.
- Vazão média (soma dos bits / soma dos ciclos): só PT, 2,4752 (v1.2
  original), 2,5391 (v1.2 regra comum) e 2,4416 (AEAD128) bits/ciclo;
  PT+AD, 4,5173, 4,6338 e 4,4560.
- Vazão máxima no conjunto comum: só PT, 4,20 (v1.2, nos dois modos) e
  4,00 (AEAD128) bits/ciclo em AD=1, PT=31; PT+AD, 5,98 (v1.2 original),
  6,20 (v1.2 regra comum) e 6,61 bits/ciclo em AD=31, PT=31.
- Grade só do AEAD128, AD e PT de 0 a 64 bytes (4225 casos): total de 37
  a 151 ciclos, média 88,7.

| AD, PT | v1.2 original (init/AD/PT/fin) | v1.2 regra comum (AD) | AEAD128 (init/AD/PT/fin) |
|---|---|---|---|
| 1, 8 | 43 (13/8/8/14) | 43 (8) | 49 (15/14/2/18) |
| 8, 8 | 51 (13/16/8/14) | 50 (15) | 49 (15/14/2/18) |
| 16, 16 | 67 (13/24/16/14) | 65 (22) | 73 (15/26/14/18) |
| 15, 17 | 59 (13/16/16/14) | 58 (15) | 62 (15/14/15/18) |
| 32, 32 | 99 (13/40/32/14) | 95 (36) | 99 (15/39/27/18) |

## Conferência com o contrato

As bordas do AEAD128, contadas a partir da aceitação, conferem com
`docs/notas/integracao-topo-aead128.md` e com as notas das etapas 3 a 5
em 5025 casos, com `CONTRACT_ERRORS: 0` e `GAP_ERRORS: 0`: init em E15,
AD cheio sem last em E12, AD vazio em E1, último AD parcial em E13, último
AD cheio em E25, PT vazio ou parcial em E1, PT cheio sem last em E12, PT
cheio com last em E13 e finalização em E17. As tabelas acima contam um
ciclo a mais por item (13 e 18) porque incluem o ciclo de aceitação do
item seguinte.

## Limites

- As fases não têm a mesma fronteira nos dois núcleos: no legado, a
  finalização absorve o último bloco de PT preenchido. A comparação justa
  é a do total; a por fase é indicativa.
- O preenchimento penaliza comprimentos múltiplos da taxa: 8 bytes no
  v1.2, que ganha um bloco inteiro de padding, e 16 bytes no AEAD128,
  cujo último bloco cheio exige uma permutação adicional. Isso explica a
  alternância de vantagem entre os núcleos.
- O legado não tem sinal de pronto. Na regra comum, o produtor usa a
  latência fixa da FSM para apresentar o AD em `end_da`; um produtor que
  só observe as portas e espere `end_associate_o` perde um ciclo por bloco
  de AD após o primeiro, como no testbench original.
- A GLS de referência do legado (`gls.sPxF6G`) usa a regra comum de envio
  e registra 63,07 períodos por operação nas janelas SAIF. Os 64,69 períodos
  correspondem à execução anterior, com espera por `end_associate_o`.
  A [comparação de PPA](../synthesis/ppa-regra-comum.md) registra as execuções
  para ambos os núcleos.
- Medição em RTL, sem pausas e com reset entre casos. Frequência e
  potência estão em `results/synthesis/etapa-ppa.md`.

## Evidências e reprodução

Ambiente: VCS `X-2025.06-SP2-5_Full64`, GCC 11.5.0, ascon-c na revisão
fixada em `sim/reference/ascon-c.rev`.

- Execução aprovada: `sim/work/latency.jyl2CP/`, com `status.tsv`,
  `latency.csv`, `latency_grid.csv`, `latency_summary.txt` e os logs. A
  execução anterior, sem o modo de regra comum, é `sim/work/latency.NC23Il/`
  (fluxo `syn/log/ppa.JQFXwx`); `latency_v12.txt`, `latency_aead128.txt` e
  `latency_grid.csv` são idênticos nas duas. A repetição de dezembro de 2026
  (`sim/work/latency.9btQwj/`) gerou `latency.csv` e `latency_grid.csv`
  idênticos.

| Arquivo | SHA-256 |
|---|---|
| `latency.csv` | `53407254197057e181d99fd38afa38b3f6d7fad4ef90b88e5c0c698deda8ba83` |
| `latency_grid.csv` | `86a11f4d55fc3cc8ce609ae092c68542410d54d6de519f4d9cba0951f4f0eed7` |
| `latency_v12.txt` | `e4efb2058238840417ef3ecd0e89356ac1d91969410bf54c15dd505bbc66d6c3` |
| `latency_v12_eager.txt` | `e1ca05229ccc6af27b33cd5ebc9066c51d976e2838803553a669ddc4fab33c2f` |
| `latency_aead128.txt` | `5562dc5b6af17cfa224f24366ed55cbb525629df156d3b912b30b0445e72378e` |

```bash
./sim/run_latency.sh
```
