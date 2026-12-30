# Ensaios complementares dos capítulos 5 e 6

As execuções usam carga de saída de 45 fF e SDF convertido por `sim/tools/sdf_cond.py`, conforme o [relatório PPA](../synthesis/etapa-ppa.md#revisão-de-dezembro-de-2026). As latências em RTL (A5) não dependem da síntese e permanecem válidas.

| Ensaio | Status | Arquivos | Observações |
|---|---|---|---|
| A1 — Estímulo SDC | feito | [CSV](gls-estimulo-sdc.csv) · [método](gls-estimulo-sdc.md) | Ambos passam 800/800 a 100 ns, 20 ns e nos menores períodos com entradas 1 ns após a subida. Com entradas na descida a 20 ns, o AEAD128 reprova. Uma variante do legado, a 18 ns com limite de transição, também reprova. |
| A2 — Energia por frequência | feito | [CSV](energia-frequencia.csv) · [método](energia-frequencia.md) | Os dois núcleos medidos a 100 ns, 20 ns e nos menores períodos. |
| A3 — Reset harmonizado | feito | [CSV](reset-harmonizado.csv) · [método](reset-harmonizado.md) | AEAD128 com reset por operação: −0,66% de energia total e −0,51% de energia dinâmica. |
| A4 — Energia por perfil | feito | [CSV](energia-perfis.csv) · [método](energia-perfis.md) | Seis medições a 10 MHz, com reset por operação. |
| A5 — Latência GMU | feito | [CSV](latencia-gmu.csv) · [método](latencia-gmu.md) | 18 medições sem divergência. |
| A6 — Modelo de fio | feito | [CSV](modelo-fio.csv) · [método](modelo-fio.md) | Modelo 70000 e carga de fio zero verificados. |
| A7 — Área por causa | feito | [CSV](area-causa.csv) · [método](area-causa.md) | Chave replicada em dois grupos de 128 FF. |
| A8 — Baseline congelada | feito | [CSV](baseline-congelada.csv) · [método](baseline-congelada.md) | 522 FF nos dois casos; diferença de área de 17,79 µm². |
| A9 — Primas V4 | feito | [CSV](rprimas.csv) · [método](rprimas.md) | V4 a 100 ns e busca concluída. Menor período amostrado aprovado: 16,4 ns. |
| A10 — Permutação compartilhada | não feito | — | Opcional e sujeita a autorização específica. |
| A11 — Consistência | feito | [CSV](consistencia-repositorio.csv) · [método](consistencia-repositorio.md) | Regra comum, versões completas e manifesto atualizados. |
