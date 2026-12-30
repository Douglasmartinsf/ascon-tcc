# Etapa 7 — Contrato de medição complementar

`sim/run_gls_common_vcs.sh` usa o produtor de DA antecipado do legado. Aceita `GLS_CLOCK_PERIOD_NS` em ns com semiperíodo representável a 1 ps, superior a 2 ns e igual ao período da síntese. O padrão é 100 ns. `GLS_TOPS` pode selecionar um único topo quando os períodos de síntese são diferentes.

`GLS_STIMULUS=sdc` aplica entradas funcionais 1 ns após a subida do relógio. O padrão `negedge` aplica as entradas na descida. No AEAD128, o verificador continua amostrando saídas na descida e o produtor lê ready 1 ns antes da subida que pode aceitar o item. No legado, a leitura ocorre na conclusão da operação correspondente. Em modo SDC, o produtor observa a baixa de `end_cipher_o` antes de reconhecer uma nova conclusão, pois o pulso anterior pode continuar alto após a subida por atraso da netlist. O reset assíncrono é excluído do atraso de entrada pelo SDC.

A simulação anota o SDF convertido por `sim/tools/sdf_cond.py`, gravado como `<topo>_cond.sdf` no diretório da execução. A conversão é interrompida se faltar o modelo condicional de um arco por borda. O `gls.tsv` registra os hashes do SDF original e do convertido.

`GLS_RESET_EACH=1` reseta o AEAD128 antes de cada transação, depois do fim observado da anterior. O padrão reseta o AEAD128 na partida. O legado reseta a cada vetor. O monitor soma apenas da subida que aceita init à subida de `end_tag_o` após o SDF. Os pulsos de reset ficam entre essas janelas.

`GLS_PROFILE=short` usa os 800 comprimentos comuns. Os perfis `da16_tc1024` e `da1024_tc1024` usam uma transação determinística por topo, com chave `00..0f`, nonce `10..1f`, DA `0x30+i` e TC `0x20+i` módulo 256. A geração reutiliza os estímulos de latência longa e verifica as saídas contra a referência C de cada variante. `LATENCY_LONG_PROFILE=gmu` mede os tamanhos 16, 64 e 1.536 B em RTL. Na ausência dessas opções, valem as cargas padrão de cada script.
