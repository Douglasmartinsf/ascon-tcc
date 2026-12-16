# Interface de cifração Ascon-AEAD128

O [contrato externo](notas/integracao-topo-aead128.md) relaciona as 28 portas e suas larguras. Os sufixos `_i` e `_o` designam entradas e saídas. Sinais sem faixa têm um bit. O [topo](../src/ascon_aead128.sv) adapta o reset e seleciona o prefixo da tag. O controlador instancia o inicializador e o datapath, cada qual com uma permutação. O datapath executa p[8] entre blocos e p[12] na finalização.

## Exemplo com AD vazio e 19 bytes de texto claro

Mantenha `resetb_i` baixo depois do reset assíncrono ativo alto e habilite `en_reg_ascon_i`. A ordem abaixo indica transferências aceitas, que podem ocorrer em ciclos não consecutivos.

| Passo | Entradas | Evento observado |
|---|---|---|
| Inicialização | Chave, nonce, `init_i=1`, `tag_truncate_i=0` | Aceitação com `init_ready_o`, seguida de `end_initialisation_o` |
| AD vazio | AD=1, bytes=0, last=1 | `end_associate_o` |
| Primeiro bloco PT | AD=0, bytes=16, last=0 | 16 bytes de ciphertext |
| Último bloco PT | AD=0, bytes=3, last=1 | 3 bytes de ciphertext e conclusão da fase |
| Finalização | `finalisation_i=1` com `finalisation_ready_o=1` | 16 bytes de tag em `end_tag_o` |

AD, bytes e last representam `associate_data_i`, `data_bytes_i` e `data_last_i`. Retire init após a aceitação. Mantenha os campos de dados estáveis com `data_valid_i=1` até a borda de subida com `data_ready_o=1`. O primeiro byte ocupa os bits 7 a 0. O núcleo inclui o padding. Para PT vazio, envie bytes=0 e last=1 sem esperar ciphertext.

Uma pausa suspende o progresso. Capture cada saída no pulso de validade, pois o consumidor não pode atrasar a entrega. Para uma tag de 12 bytes, use `tag_truncate_i=1` e `tag_bytes_i=12` no init. Valores fora de 4 a 16 bloqueiam esse init. Mantenha o comprimento fixo por chave conforme o [contrato de truncamento](notas/etapa-6-truncamento.md).
