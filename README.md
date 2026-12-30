# Implementação e avaliação de desempenho, área e energia de um núcleo de cifração Ascon-AEAD128 em hardware

**Douglas Martins Figueiró** · Engenharia de Computação · Universidade Federal de Santa Maria · 2026
Orientação do Prof. Dr. Mateus Beck Rutzig

Este trabalho compara duas implementações em SystemVerilog. O núcleo de referência deriva do [ASCON_SPI de Lorenzo Moreira Donatti](https://github.com/LorenzoDonatti/ASCON_SPI/tree/77bb7b26ffa43d88790514d17318e47957c5edec). A migração para o NIST SP 800-232 altera o processamento dos blocos, a representação dos bytes e o protocolo de controle.

| Topo | Função | Interface de dados |
|---|---|---|
| `ascon` | Ascon-128 v1.2, padrão dos scripts de síntese | Blocos de 64 bits |
| `ascon_aead128` | Cifração autenticada com tag de 4 a 16 bytes | Blocos de 128 bits com valid/ready |

## Primeira execução

Na raiz do clone, com Bash, Git, GCC, Python 3 e utilitários GNU, execute os testes de transporte e reproduza os 1.089 vetores oficiais. O segundo comando baixa a referência C na primeira execução.

```bash
python3 sim/tools/test_stage1.py
./sim/run_reference.sh
```

Com Synopsys VCS, execute `./sim/run_stage6_truncation.sh` para incluir as regressões anteriores e os 13 tamanhos de tag. Consulte o [guia de reprodução](docs/reproducao.md) para os demais fluxos.

## Resultados do conjunto comum

Nas 800 operações curtas, o AEAD128 consumiu em média 4% mais ciclos. Em regime, a vazão de texto claro aumentou 23%. A diferença decorre do peso dos custos fixos de inicialização e finalização nas mensagens curtas.

| Métrica | Ascon-128 v1.2 | Ascon-AEAD128 |
|---|---:|---:|
| Área de células (µm²) | 14.080,6 | 35.776,1 |
| Latência média RTL (ciclos) | 63,02 | 65,53 |
| Vazão em regime (Mbit/s) | 80,00 | 98,46 |
| Vazão média de texto claro (Mbit/s) | 25,39 | 24,42 |
| Potência dinâmica (µW) | 44,07 | 75,78 |
| Potência de fuga (µW) | 77,30 | 266,33 |
| Potência total (µW) | 121,37 | 342,11 |
| Energia total por operação (pJ) | 765,5 | 2.242,4 |

[Comparação pela regra comum de envio](results/synthesis/ppa-regra-comum.md) a 10 MHz, SAED32 HVT, canto lento, 0,75 V, 125 °C e carga de saída de 45 fF. A potência é estimada com atividade das netlists nas janelas ativas. A tag tem 16 bytes. O hardware implementa cifração. Decifração e mascaramento do nonce ficam fora do escopo.

## Onde encontrar cada artefato

- [Índice das 14 tabelas do TCC e limitações](docs/resultados.md)
- [RTL e hierarquia](src/README.md) e [linha de base preservada](baselines/ascon-core-v1/README.md)
- [Documentação técnica](docs/README.md) e [protocolo externo](docs/notas/integracao-topo-aead128.md)
- [Simulação e cobertura](sim/README.md) e [síntese e equivalência](syn/README.md)
- [Resultados](results/README.md) e [ensaios complementares](results/revisao-caps-5-6/RESUMO.md)
- [Origem do projeto](third_party/README.md) e [referência em C](sim/reference/README.md)

## Citação e atribuições

Figueiró, Douglas Martins. *Implementação e avaliação de desempenho, área e energia de um núcleo de cifração Ascon-AEAD128 em hardware*. Universidade Federal de Santa Maria, 2026. [Metadados de citação](CITATION.cff) · [Histórico](CHANGELOG.md).

Para reproduzir os resultados da monografia, cite a versão `v1.1.1`. A `v1.0.0` contém os resultados anteriores à correção da carga de saída e da anotação do SDF, descrita no [histórico](CHANGELOG.md). Para uma adaptação, informe o commit utilizado. A [licença dos vetores](sim/vectors/ascon-aead128/LICENSE) acompanha os KATs. Este repositório não declara uma licença geral para o conjunto do código.

## Integridade da cópia

Execute `sha256sum -c SHA256SUMS` na raiz de um clone limpo em ambiente Linux, com finais de linha originais. O manifesto cobre todos os arquivos regulares versionados, exceto o próprio manifesto. Confira separadamente o submódulo com `git ls-tree HEAD third_party/ASCON_SPI`. O identificador esperado é `77bb7b26ffa43d88790514d17318e47957c5edec`. Para os hashes das execuções anteriores, consulte o [guia de evidências](docs/resultados.md).
