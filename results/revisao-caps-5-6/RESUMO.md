# Ensaios complementares dos capítulos 5 e 6

| Ensaio | Status | Arquivos | Commit | Observações |
|---|---|---|---|---|
| A1 — Estímulo SDC | falhou | [CSV](gls-estimulo-sdc.csv) · [método](gls-estimulo-sdc.md) | 83ae341 | Ambos passam a 100 ns; AEAD128 passa a 20 ns. Legado a 20 ns e ambos nos menores períodos reprovam. |
| A2 — Energia por frequência | falhou | [CSV](energia-frequencia.csv) · [método](energia-frequencia.md) | 83ae341 | AEAD128 medido a 20 e 100 ns. Legado a 20 ns e os menores períodos ficaram sem SAIF aprovado. |
| A3 — Reset harmonizado | feito | [CSV](reset-harmonizado.csv) · [método](reset-harmonizado.md) | 83ae341 | AEAD128 com reset por operação: −0,63% de energia total e −0,29% de energia dinâmica. |
| A4 — Energia por perfil | feito | [CSV](energia-perfis.csv) · [método](energia-perfis.md) | 83ae341 | Seis medições a 10 MHz, com reset por operação. |
| A5 — Latência GMU | feito | [CSV](latencia-gmu.csv) · [método](latencia-gmu.md) | 81d7e93 | 18 medições sem divergência. |
| A6 — Modelo de fio | feito | [CSV](modelo-fio.csv) · [método](modelo-fio.md) | b237a4c | Modelo 70000 e carga de fio zero verificados. |
| A7 — Área por causa | feito | [CSV](area-causa.csv) · [método](area-causa.md) | ba6ecf0 | Chave replicada em dois grupos de 128 FF. |
| A8 — Baseline congelada | feito | [CSV](baseline-congelada.csv) · [método](baseline-congelada.md) | 4689a8d | 522 FF nos dois casos; diferença de área de 5,08 µm². |
| A9 — Primas V4 | feito | [CSV](rprimas.csv) · [método](rprimas.md) | 83ae341 | V4 a 100 ns e busca concluída. Menor período amostrado aprovado: 16,7 ns. |
| A10 — Permutação compartilhada | não feito | — | — | Opcional e sujeita a autorização específica. |
| A11 — Consistência | feito | [CSV](consistencia-repositorio.csv) · [método](consistencia-repositorio.md) | 83ae341 | Regra comum, versões completas e manifesto atualizados. |
