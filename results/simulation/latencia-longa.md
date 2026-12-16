# Latência e vazão de operações longas

A simulação RTL mede o tempo da aceitação da inicialização até a primeira ativação de `end_tag_o`. Os dois núcleos recebem o mesmo par de comprimentos de dados associados (AD) e texto claro (PT) e os mesmos padrões de chave, nonce e dados da medição de mensagens curtas. Cada caso usa uma etiqueta de 16 bytes. A regra comum apresenta as entradas no primeiro ciclo permitido pela interface de cada núcleo. No `ascon`, os blocos seguintes de AD são enviados usando a latência fixa, com intervalo de sete ciclos entre blocos. O `ascon_aead128` recebe cada transferência por um handshake.

A seleção inclui cinco pares de comprimentos iguais, quatro pares assimétricos e blocos finais parciais em ambos os núcleos no par de 255 e 257 bytes. Os casos de 16 e 32 bytes em cada entrada também pertencem à regressão das 800 operações. Os formatos são gerados para cada implementação a partir da mesma chave, nonce, AD e PT. As cópias de trabalho dos testbenches e do gerador C ampliam a capacidade dos vetores.

## Resultados

| AD (bytes) | PT (bytes) | v1.2 (ciclos) | AEAD128 (ciclos) | v1.2 (Mbit/s) | AEAD128 (Mbit/s) | Variação da vazão |
|---:|---:|---:|---:|---:|---:|---:|
| 16 | 16 | 65 | 73 | 19,69 | 17,53 | −10,96% |
| 32 | 32 | 95 | 99 | 26,95 | 25,86 | −4,04% |
| 64 | 64 | 155 | 151 | 33,03 | 33,91 | +2,65% |
| 256 | 256 | 515 | 463 | 39,77 | 44,23 | +11,23% |
| 1 024 | 1 024 | 1 955 | 1 711 | 41,90 | 47,88 | +14,26% |
| 16 | 64 | 113 | 112 | 45,31 | 45,71 | +0,89% |
| 16 | 256 | 305 | 268 | 67,15 | 76,42 | +13,81% |
| 16 | 1 024 | 1 073 | 892 | 76,35 | 91,84 | +20,29% |
| 1 024 | 16 | 947 | 892 | 1,35 | 1,43 | +6,17% |
| 255 | 257 | 508 | 452 | 40,47 | 45,49 | +12,39% |

A vazão divide os bits de texto claro pelo tempo total da operação, calculado a 10 MHz a partir dos ciclos medidos. A variação é a razão das vazões calculada antes do arredondamento. Para o par de 1 024 bytes por entrada, a latência cai 12,48% e a vazão de texto claro sobe 14,26%. O ganho é de 20,29% com 16 bytes de AD e 1 024 de PT e de 6,17% com os comprimentos invertidos. Em regime, a linha de base processa blocos de AD de 64 bits em sete ciclos e blocos de PT de 64 bits em oito ciclos. Por isso, o ganho do Ascon-AEAD128, com blocos de 128 bits em 13 ciclos, é maior na carga dominada por texto claro.

Todos os casos passaram em ambos os núcleos. O `ascon` conferiu texto cifrado e etiqueta com a referência C v1.2. O `ascon_aead128` verificou 189 fragmentos e 10 etiquetas contra a referência C da SP 800-232. A conferência dos modelos de ciclos e as checagens de protocolo passaram. A [estimativa de energia com a regra comum](../synthesis/ppa-regra-comum.md) usa 800 operações curtas em simulação das netlists mapeadas.

## Reprodução

```bash
./sim/run_latency_long.sh
```

Execução `sim/work/latency_long.7AQT00/` com VCS `X-2025.06-SP2-5_Full64`. O script registra os resultados por fase, as saídas AEAD128, os logs e o manifesto `SHA256SUMS` no diretório da execução. A referência C v1.2 vem da revisão `b359dc54e323608008d859d54158570437a40425` (`v1.2.8`) do ascon-c. A referência C do Ascon-AEAD128 vem da revisão `446347f21b209f3921c65ece70027c366cbe1693`, fixada em `sim/reference/ascon-c.rev`. [Tabela CSV](latencia-longa.csv).
