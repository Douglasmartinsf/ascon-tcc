# TCC — hardware ASCON

Desenvolvimento de hardware Ascon-128 v1.2 e migração para Ascon-AEAD128. O core deriva de [ASCON_SPI](https://github.com/LorenzoDonatti/ASCON_SPI), de Lorenzo Moreira Donatti, commit `77bb7b26ffa43d88790514d17318e47957c5edec`.

## Estrutura

- `src/`: RTL sintetizável, topo `ascon`.
- `src/ascon_aead128.sv`: topo público de cifração Ascon-AEAD128, separado do legado.
- `sim/`: testbenches e vetores.
- `syn/`: elaboração Fusion Compiler, mapeamento Design Compiler, equivalência formal, potência e restrições.
- `baselines/ascon-core-v1/`: referência Ascon-128 v1.2.

## Desenvolvimento

A baseline corresponde ao core direto sem SPI/UART, validado com 800 vetores. O histórico registra as alterações de infraestrutura, lógica, testes e documentação.

A infraestrutura separa testbenches, ferramentas e listas, isola as execuções e reúne as restrições no SDC canônico. O upstream está referenciado por submódulo.

[Requisitos](docs/notas/etapa-1-requisitos.md) e [interface](docs/notas/etapa-1-interface.md) definem a migração.

A etapa 1 acrescenta conversões little-endian, transporte e verificação dos 1089 KATs com referência C.

A etapa 2 implementa constantes, contador, permutação e inicialização padronizadas, verificadas isoladamente.

A etapa 3 integra inicialização, absorção de blocos completos de 128 bits e p[8] no módulo `ascon_aead128_controller`, com handshake e testes contra o trace da referência C.

A etapa 4 acrescenta [AD, padding e separação de domínio](docs/notas/etapa-4-ad.md), com comprimentos válidos, último bloco e tratamento de AD vazio, parcial, exato e multibloco.

A primeira entrega da etapa 5 implementa [PT e ciphertext](docs/notas/etapa-5-pt.md), com padding e sequência de p[8] próprios da fase.

O complemento da etapa 5 implementa [finalização e tag](docs/notas/etapa-5-finalizacao.md). A suíte compara ciphertext e tag com os 1089 KATs fixados e com a referência C em 1558 transações, verificando M2 no controlador padronizado.

A [integração do topo](docs/notas/integracao-topo-aead128.md) expõe `ascon_aead128` com reset externo ativo alto e valida os mesmos KATs pelas portas públicas. `./sim/run_top.sh` executa o teste e todas as regressões; `TOP_MODULE=ascon_aead128 ./syn/run_fc.sh` seleciona o novo topo. `ascon` mantém v1.2 e permanece o padrão da síntese. As execuções de síntese ficam isoladas por topo e identificador.

A primeira entrega da etapa 6 acrescenta [truncamento de tag](docs/notas/etapa-6-truncamento.md), configurado no init, com prefixos de 4 a 16 bytes e 128 bits como padrão. `./sim/run_stage6_truncation.sh` verifica os comprimentos e preserva todas as regressões. A aplicação mantém o tamanho por chave; nonce masking permanece pendente.

As métricas da etapa 7 usam o RTL após a etapa 6 e a regra comum de envio. O [relatório PPA](results/synthesis/etapa-ppa.md) reúne síntese SAED32 HVT, equivalência formal, GLS e potência. O [resumo de latência](results/simulation/latencia.md) registra a comparação em RTL e os [ensaios complementares](results/revisao-caps-5-6/RESUMO.md) reúnem as medições para a revisão dos capítulos 5 e 6. Nonce masking fica como trabalho futuro.
