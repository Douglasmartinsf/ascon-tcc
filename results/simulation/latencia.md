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

Ciphertext e tag são conferidos nos dois núcleos: no legado, como no
testbench original; no AEAD128, contra a referência C fixada
(`sim/reference/ascon-c.rev`).

## Resultados

`./sim/run_latency.sh` terminou com retorno **0**, com todas as etapas
aprovadas (reference, v12, aead128, grid, table).

| Ciclos (800 pares) | v1.2 mín/méd/máx | AEAD128 mín/méd/máx |
|---|---|---|
| Total | 43 / 64,64 / 99 | 49 / 65,53 / 99 |
| Inicialização | 13 | 15 |
| AD | 8 / 21,00 / 40 | 14 / 21,25 / 39 |
| PT | 8 / 16,64 / 32 | 2 / 11,28 / 27 |
| Finalização | 14 | 18 |

- Modelo fechado, confirmado em todos os casos (`MODEL_MISMATCHES: 0`):
  - v1.2: total = 19 + 8 × (blocos AD preenchidos + blocos PT preenchidos).
  - AEAD128: total = 15 + AD + PT + 18. No AD, cada bloco cheio sem last
    custa 13 ciclos, o último parcial 14, o último cheio 26 e o AD vazio 2.
    No PT, cada bloco cheio sem last custa 13, o último parcial 2, o último
    cheio 14 e o PT vazio 2.
- Razão v1.2/AEAD128 no total: 0,82 a 1,11, média 0,98. O AEAD128 é mais
  rápido em 304 pares, empata em 113 e é mais lento em 383.
- Vazão em regime permanente: 64/8 = 8 bits/ciclo no v1.2 e 128/13 ≈
  9,85 bits/ciclo no AEAD128.
- Vazão máxima no conjunto comum: só PT, 4,20 (v1.2) e 4,00 (AEAD128)
  bits/ciclo em AD=1, PT=31; PT+AD, 5,98 e 6,61 bits/ciclo em AD=31, PT=31.
- Grade só do AEAD128, AD e PT de 0 a 64 bytes (4225 casos): total de 37
  a 151 ciclos, média 88,7.

| AD, PT | v1.2 (init/AD/PT/fin) | AEAD128 (init/AD/PT/fin) |
|---|---|---|
| 1, 8 | 43 (13/8/8/14) | 49 (15/14/2/18) |
| 8, 8 | 51 (13/16/8/14) | 49 (15/14/2/18) |
| 16, 16 | 67 (13/24/16/14) | 73 (15/26/14/18) |
| 15, 17 | 59 (13/16/16/14) | 62 (15/14/15/18) |
| 32, 32 | 99 (13/40/32/14) | 99 (15/39/27/18) |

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
- O legado mantém o protocolo do testbench original; o atalho
  `end_da→conf_da` da FSM não é usado, porque o produtor não observa o
  consumo do bloco.
- Medição em RTL, sem pausas e com reset entre casos. Frequência e
  potência estão em `results/synthesis/etapa-ppa.md`.

## Evidências e reprodução

Ambiente: VCS `X-2025.06-SP2-5_Full64`, GCC 11.5.0, ascon-c na revisão
fixada em `sim/reference/ascon-c.rev`.

- Execução aprovada: `sim/work/latency.NC23Il/` (fluxo `syn/log/ppa.JQFXwx`; os CSVs são idênticos aos das execuções anteriores), com `status.tsv`,
  `latency.csv`, `latency_grid.csv`, `latency_summary.txt` e os logs.

| Arquivo | SHA-256 |
|---|---|
| `latency.csv` | `5e09b1452a0d4395c5820ccfee0abe830c7e7fa2a865316ee6ff0787ef1a1705` |
| `latency_grid.csv` | `86a11f4d55fc3cc8ce609ae092c68542410d54d6de519f4d9cba0951f4f0eed7` |
| `latency_v12.txt` | `e4efb2058238840417ef3ecd0e89356ac1d91969410bf54c15dd505bbc66d6c3` |
| `latency_aead128.txt` | `5562dc5b6af17cfa224f24366ed55cbb525629df156d3b912b30b0445e72378e` |

```bash
./sim/run_latency.sh
```
