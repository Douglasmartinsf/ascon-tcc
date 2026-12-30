# Simulação

`tb/` contém testbenches; `tools/`, utilitários; `filelists/`, listas VCS; `lib/`, helpers. Os 800 vetores v1.2 permanecem em `test_vectors.sv`.

## Cobertura

| Suíte | Verificação |
|---|---|
| Core legado | 800 vetores, clock de 10 MHz |
| Etapa 1 | Referência C, 1089 KATs, parser/transporte e conversões LE |
| Etapa 2 | 5424 permutações, 46104 estados de rodada e 323 inicializações |
| Datapath da etapa 3 | 515 sequências de três blocos, 1545 absorções e 12360 estados de rodada |
| Controlador da etapa 3 | 323 inicializações encadeadas a 969 blocos e 7752 estados de rodada |
| AD da etapa 4 | 469 casos, 1933 transferências, 1959 permutações e 15672 estados de rodada |
| PT da etapa 5 | 1558 casos AD/PT, 3535 transferências PT, 3497 fragmentos de ciphertext e 41672 estados de rodada AD/PT |
| AEAD da etapa 5 | 1558 tags, 18696 estados de rodada de finalização e 1089 KATs completos de ciphertext/tag |
| Topo público | 1558 transações, 3497 fragmentos, 1558 tags, 1089 KATs completos e 16 pontos de aborto por reset externo |
| Truncamento da etapa 6 | 13 comprimentos, 20254 transações, 14157 prefixos derivados dos KATs e 208 abortos |
| Latência e vazão | 800 pares (AD, PT) comuns aos dois núcleos e grade AEAD128 de 4225 casos, com conferência do contrato |
| Netlist mapeada | 800 vetores no `ascon` e 800 operações no `ascon_aead128` com SDF, gerando SAIF |

As suítes `./sim/run_stage1.sh`, `./sim/run_stage2.sh`, `./sim/run_stage3.sh`, `./sim/run_stage4.sh`, `./sim/run_stage5_pt.sh` e `./sim/run_stage5.sh` incluem regressões da baseline e do core ativo. O topo legado ainda executa v1.2; a cifração AEAD128 é verificada diretamente no controlador padronizado.

`./sim/run_top_vcs.sh` verifica a interface pública de `ascon_aead128`, sem observar hierarquia ou estados internos. O modo opcional do gerador C exporta `top.txt` somente com entradas, ciphertext e tag. O testbench confere handshakes, latências, reset externo ativo alto, pausas, captura das entradas e bytes emitidos, que são comparados com C e os KATs por `verify_aead.py`. `./sim/run_top.sh` agrega o teste à suíte completa da etapa 5.

`./sim/run_truncation_vcs.sh` usa o teste público com `TEST_TRUNCATION=1`, repetindo os 1558 casos para cada comprimento de 4 a 16 bytes. `verify_truncated_tags.py` compara os bytes emitidos com o ciphertext C e o prefixo da tag C/KAT, incluindo o comprimento observado. O monitor também verifica os bytes altos zerados. Há configurações inválidas, captura, modo padrão, pausas e reset. `./sim/run_stage6_truncation.sh` agrega o teste e todas as regressões anteriores; o mascaramento do nonce fica como trabalho futuro.

`./sim/run_aead128_vcs.sh` usa o modo opcional de finalização do gerador C e o testbench compartilhado de PT com `TEST_FINALIZATION=1`. Compara os dois XORs finais, as doze rodadas e a tag em 1558 transações. `verify_aead.py` confere ciphertext mais tag realmente emitidos pelo RTL contra C e o CT completo dos 1089 KATs. O teste inclui pausas, pedidos inválidos/repetidos e dez pontos de reset adicionais na finalização. `./sim/run_stage5.sh` verifica M2 no controlador e preserva o teste do subconjunto PT.

`./sim/run_pt_vcs.sh` verifica init/AD/PT contra o trace original C, incluindo ciphertext e o estado com padding final de PT. `tools/verify_pt_ciphertext.py` confere os bytes emitidos pelo RTL nas 1558 transações contra C e nos primeiros 1089 casos contra os ciphertexts do KAT, sem tags. Há PT vazio, parcial, exato e multibloco, descritores inválidos, pausas e doze pontos de aborto por reset. Essa suíte preserva a verificação do subconjunto PT sem solicitar finalização.

`./sim/run_ad_vcs.sh` verifica AD vazio, parcial, exato e multibloco, padding e separação de domínio. `tools/ad_reference.c` captura os estados do trace original de `aead.c`; o teste RTL compara cada absorção, rodada e estado ao encerrar AD. Há casos de 0 a 256 bytes, bytes inválidos altos não nulos, pausas, descritores inválidos, captura de entradas e aborto por reset.

`./sim/run_controller_vcs.sh` verifica a integração da inicialização com três blocos de 16 bytes por transação. `tools/controller_reference.c` captura a inicialização, a absorção e as oito rodadas de cada bloco diretamente do trace de `aead.c`, sem alterar o checkout C. O teste cobre captura de entradas, prioridade de init, pedidos ocupado, pausas, conclusões de um ciclo, reinicialização e aborto por reset. Padding e fases AD/PT não são exercitados no RTL dessa suíte.

`./sim/run_datapath_vcs.sh` verifica isoladamente carga, XOR de 128 bits, retenção, reset, pausas, comandos ocupado e p[8] encadeadas. Os vetores são gerados por `tools/datapath_reference.c` com a referência C fixada, incluindo padrões assimétricos, bits isolados e sequências de 48 bytes. O teste confere cada rodada e a escrita final; não executa padding nem AEAD completo.

`./sim/run_latency.sh` mede, em RTL, os ciclos da aceitação da inicialização até `end_tag_o` nos dois núcleos, por fase, com os mesmos 800 pares de comprimentos sem preenchimento extraídos de `test_vectors.sv` (AD de 1 a 32 bytes, PT de 8 a 32). `tb/ascon_latency_tb.sv` repete o protocolo de `tb/ascon_tb.sv`; `tb/ascon_aead128_latency_tb.sv` dirige o topo público sem pausas e confere ciphertext e tag contra `tools/latency_reference.c`. `tools/latency_table.py` gera `latency.csv`, a grade AEAD128 e confere um modelo fechado de ciclos. O [resumo](../results/simulation/latencia.md) traz os números.

`./sim/run_gls_vcs.sh` simula as netlists do Design Compiler com os modelos de célula de `CELL_VERILOG` e o SDF da execução (`DC_RUN_ASCON`, `DC_RUN_AEAD128`). Antes de compilar, recusa sínteses com período diferente dos 100 ns dos testbenches e netlists ou SDFs com hash diferente do registrado pelo `run_dc.sh`. Antes da compilação, `tools/sdf_cond.py` converte os arcos do SDF qualificados por borda (XOR, MUX e somadores) em arcos condicionais ao estado, forma usada pelos modelos da SAED32; sem isso, o VCS aplica o mesmo atraso às duas bordas. O `gls.tsv` registra o hash do SDF convertido. O `ascon` repete os 800 vetores com `tb/ascon_tb.sv`; o `ascon_aead128` usa `tb/gls_ascon_aead128_tb.sv` com a mesma carga e a referência `tools/gls_reference.c`. `tb/gls_saif_monitor.sv` registra o SAIF só nas janelas ativas de cada operação, da borda que aceita a inicialização até `end_tag_o`, suspendendo a contagem entre operações; assim o *reset* que o testbench legado aplica entre vetores fica fora da medida. Cada topo grava `gls.tsv` com a execução DC, os hashes da netlist, do SDF e do SAIF, a instância, o período e a janela, conferida com a `DURATION` do SAIF; `syn/run_power.sh` usa esses dados.

## Organização das execuções

Os executores registram logs em diretórios exclusivos de `work/`. Nas suítes, `status.tsv` reúne os códigos de saída; verificações independentes continuam após falhas. A baseline é simulada em uma cópia de trabalho. A referência C usa revisão fixada e seu checkout é verificado pelos scripts.

Os resumos em `results/` registram os resultados de cada etapa.

Na etapa 7, a [revisão dos capítulos 5 e 6](../results/revisao-caps-5-6/RESUMO.md) usa modos opcionais para alinhar o estímulo ao SDC, harmonizar o reset e executar os perfis de carga. O [contrato de medição](../docs/notas/etapa-7-revisao-gls.md) lista os parâmetros de execução e as janelas SAIF.
