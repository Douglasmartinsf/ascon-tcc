# Documentação

## Consulta rápida

- [Tabelas 1 a 14, limites e manifestos históricos](resultados.md)
- [Como reproduzir os experimentos](reproducao.md)
- [Interface atual e exemplo de transação](interface.md)
- [Revisão das simulações com atrasos](notas/etapa-7-revisao-gls.md)

## Histórico técnico

- [Cronograma histórico](cronograma-migracao-ascon-sp800-232.md): etapas e critérios de aceitação.
- [Requisitos](notas/etapa-1-requisitos.md): diferenças entre v1.2 e Ascon-AEAD128.
- [Interface](notas/etapa-1-interface.md): proposta inicial de protocolo e ordem de bytes.
- [Permutação e inicialização](notas/etapa-2-primitiva-inicializacao.md): contratos dos módulos padronizados.
- [Datapath de 128 bits e p[8]](notas/etapa-3-datapath.md): comandos, pausas e verificação direta.
- [Controlador integrado da etapa 3](notas/etapa-3-controlador.md): inicialização, handshake de blocos completos e verificação contra o trace C.
- [AD da etapa 4](notas/etapa-4-ad.md): comprimentos, padding, separação de domínio, pausas e verificação.
- [PT da etapa 5](notas/etapa-5-pt.md): ciphertext, padding final e verificação de AD/PT.
- [Finalização da etapa 5](notas/etapa-5-finalizacao.md): p[12], tag, protocolo de conclusão e verificação de M2.
- [Topo público Ascon-AEAD128](notas/integracao-topo-aead128.md): interface externa, KATs por portas públicas e seleção na síntese.
- [Truncamento da etapa 6](notas/etapa-6-truncamento.md): comprimento capturado no init, prefixos de tag e regressões.
- [Organização](notas/organizacao-projeto.md): caminhos e executores.

Os [resultados](../results/README.md) incluem os relatórios de simulação e síntese. Os geradores administrativos e seus documentos permanecem no [histórico](https://github.com/Douglasmartinsf/ascon-tcc/tree/b6be288/output).
