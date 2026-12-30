# Histórico de versões

## v1.1.1

- Correção de `syn/run_collect_ppa.sh`, que ainda apontava para as execuções da v1.0.0. As tabelas publicadas não mudam.
- Uso da regra comum de envio em `syn/run_ppa_flow.sh`, como nas tabelas publicadas.
- Conversão de SDF tolerante a espaços e com recusa de arcos por borda em formato não reconhecido. Os SDFs do trabalho têm conversão idêntica.
- Registro da razão de energia a 10 MHz com entradas após a subida nos dois núcleos e da unidade da carga de saída.

## v1.1.0

- Correção da carga de saída em `syn/script/ascon.sdc` de 0,045 para 45 fF. O SDC original usava 0,045 pF, e a biblioteca SAED32 usa fF.
- Conversão dos arcos do SDF qualificados por borda em arcos condicionais ao estado, com `sim/tools/sdf_cond.py`. Sem ela, o VCS aplicava o mesmo atraso às duas bordas em XOR, MUX e somadores.
- Repetição da síntese, da equivalência formal, da simulação com atrasos, da estimativa de potência e dos ensaios complementares dependentes delas.
- Sem alterações no RTL, na linha de base e nas latências em RTL.

## v1.0.0 · Preparação para congelamento

- Consolidação da interface, instruções de reprodução e índice das tabelas da monografia.
- Remoção dos geradores do cronograma e do guia da etapa 1, dos documentos administrativos gerados e de pastas sem conteúdo técnico. Os arquivos continuam na [revisão anterior](https://github.com/Douglasmartinsf/ascon-tcc/tree/b6be288).
- Preservação do RTL, linha de base, testbenches, restrições, scripts e resultados da revisão experimental.

## Revisão experimental · b6be288

- Migração do núcleo v1.2 para Ascon-AEAD128 com interface de 128 bits, finalização e truncamento configurável da tag.
- Verificação das primitivas, controlador e topo por comparação com a referência em C e vetores oficiais.
- Síntese SAED32 HVT, equivalência, simulação com atrasos e avaliação de área, desempenho e energia pela regra comum de envio.

## Linha de base · cfa4edd

- Preservação do núcleo Ascon-128 v1.2 sem SPI/UART e dos 800 vetores de regressão.
