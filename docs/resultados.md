# Evidências experimentais do TCC

A bibliografia identifica a [linha de base de Ascon-128 v1.2](https://github.com/Douglasmartinsf/ascon-tcc/tree/cfa4edd144b43e6d9873cd025a9b5066068676c6/baselines/ascon-core-v1) e a versão `v1.1.1` deste repositório, com os resultados da monografia. A [revisão `b6be288`](https://github.com/Douglasmartinsf/ascon-tcc/tree/b6be2880de2fe3bd9edff7497f5bf62af68b05c6) e a `v1.0.0` preservam os resultados anteriores à [correção da carga de saída e do SDF](../results/synthesis/etapa-ppa.md#revisão-de-dezembro-de-2026). As notas por etapa registram como o inicializador e o datapath passaram a usar instâncias distintas de permutação.

## Onde conferir as tabelas

| Tabelas | Evidências e critério de leitura |
|---|---|
| 1 | [Cobertura das suítes](../sim/README.md), [topo público](../results/simulation/integracao-topo-aead128.md) e [truncamento](../results/simulation/etapa-6-truncamento.md). Os 1.089 KATs integram as 1.558 transações. |
| 2 e 3 | [Latência e vazão](../results/simulation/latencia.md). Use 63,02 ciclos no legado pela regra comum. Os 64,64 ciclos correspondem ao produtor original. |
| 4 | [Cargas de até 1.024 bytes](../results/simulation/latencia-longa.md) |
| 5 | [Tamanhos de referência GMU](../results/revisao-caps-5-6/latencia-gmu.md) |
| 6 | [GLS de referência](../results/synthesis/ppa-regra-comum.md) e [variação do instante de estímulo](../results/revisao-caps-5-6/gls-estimulo-sdc.md) |
| 7 a 9 | [Mapeamento](../results/synthesis/etapa-ppa.md), [área por bloco](../results/synthesis/ppa_blocos.csv) e [classificação funcional](../results/revisao-caps-5-6/area-causa.md) |
| 10 | [Sínteses por período](../results/synthesis/ppa.csv), [simulações com atrasos](../results/revisao-caps-5-6/gls-estimulo-sdc.md) e [sensibilidade ao modelo de fio](../results/revisao-caps-5-6/modelo-fio.md) |
| 11 | [Potência e energia a 10 MHz](../results/synthesis/ppa-regra-comum.csv) nas janelas ativas. As parcelas interna, de chaveamento e da rede de relógio estão em [ppa.csv](../results/synthesis/ppa.csv). |
| 12 | [Energia por frequência](../results/revisao-caps-5-6/energia-frequencia.md) |
| 13 | [Perfis de carga](../results/revisao-caps-5-6/energia-perfis.md) e [reset por operação](../results/revisao-caps-5-6/reset-harmonizado.md) |
| 14 | Cruze a [área mapeada](../results/synthesis/etapa-ppa.md) com as vazões das tabelas 3 e 4. Para obter bit/ciclo/kGE, divida a vazão em bit/ciclo pela área em milhares de portas equivalentes. As frequências dos menores períodos vêm da tabela 10, e as energias, da tabela 11. |

## Limites da comparação

Os números de área representam células mapeadas. O fluxo usa modelos estatísticos de fio, sem extração de parasitas de um layout final. A energia por operação considera a potência estimada durante a janela ativa. O comportamento com intervalos ociosos depende do sistema que usa o núcleo.

Folga não negativa na análise estática não garante aprovação da simulação com atrasos. Nos [ensaios A1 e A2](../results/revisao-caps-5-6/RESUMO.md), com entradas aplicadas 1 ns após a subida do relógio, os dois núcleos passaram as 800 operações a 100 ns, a 20 ns e nos menores períodos testados, de 18,0 ns no v1.2 e 12,5 ns no AEAD128. Com entradas aplicadas na descida a 20 ns, o AEAD128 reprovou, pois o SDC reserva apenas 1 ns para o atraso de entrada. O compartilhamento de permutação (A10) permanece uma proposta sem medição.

## Como interpretar os hashes

Os manifestos de simulação identificam arquivos das execuções originais. Para verificar um deles, extraia a revisão correspondente em uma pasta separada e execute o comando nessa raiz. Exemplo para truncamento, a partir da raiz do repositório:

```bash
pasta=$(mktemp -d)
git archive 9863f2e | tar -x -C "$pasta"
(cd "$pasta" && sha256sum -c results/simulation/etapa-6-truncamento.sha256)
```

| Ensaio | Revisão com correspondência integral |
|---|---|
| Datapath e controlador | `1268545` e `4a25d00` |
| AD e PT | `3372e96` e `836916a` |
| Finalização, integração e truncamento | `d944dc7`, `db7da32` e `9863f2e` |

Em M0 (`0de1dad`), M1 (`ed21fc7`) e organização (`485734d`), respectivamente 15, 17 e 11 entradas não puderam ser confirmadas nos caminhos desses commits. Os registros históricos foram mantidos. Para auditar a síntese, consulte também o [manifesto de fontes PPA](../results/synthesis/ppa_fontes.tsv). Os logs locais e as bibliotecas externas não acompanham o clone.
