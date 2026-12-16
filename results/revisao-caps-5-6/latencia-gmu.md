# A5 — Latência nas cargas GMU (L4)

`LATENCY_LONG_PROFILE=gmu ./sim/run_latency_long.sh` executa 16, 64 e 1.536 bytes com a regra comum. Em `so_tc`, o v1.2 recebe 1 B de DA para respeitar sua interface e o AEAD128 recebe DA vazio. Em `so_da`, o v1.2 recebe 8 B de TC e o AEAD128 recebe TC vazio. `da_igual_tc` usa os mesmos comprimentos nos dois topos. O CSV registra os comprimentos realmente apresentados.

O VCS confere ciphertext e etiqueta contra as referências C fixadas e conta ciclos da aceitação do init à indicação de etiqueta. No legado, o modelo é `20 + 7 × (⌊DA/8⌋+1) + 8 × (⌊TC/8⌋+1)`. No AEAD128, a Eq. 5.1 é `33 + 13 × (nA+nP) + cA+cP`. Em uma fase vazia, `n=0` e `c=2`. Para comprimento positivo exato em múltiplos de 16, `n=⌊bytes/16⌋−1` e `c=26` no DA ou `14` no TC. Para carga parcial, `n=⌊bytes/16⌋` e `c=14` no DA ou `2` no TC.

Execução aprovada: `sim/work/latency_long.4Iw2hh/`. São 18 contagens sem divergência. Com 1.536 B em cada entrada, os valores são 2.915 e 2.543 ciclos, respectivamente. A primeira tentativa (`sim/work/latency_long.FxgerB/`) excedeu o limite de 2.000 ciclos do testbench AEAD128 nesse último caso. A única repetição elevou o limite na cópia de trabalho GMU para 2.643 ciclos.

Ensaio RTL, sem netlist, SDF ou SAIF. Os hashes de estímulos, fontes geradas e saídas estão em `sim/work/latency_long.4Iw2hh/SHA256SUMS`.
