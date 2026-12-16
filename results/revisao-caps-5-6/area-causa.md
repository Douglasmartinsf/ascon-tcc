# A7 — Área por causa (J1, J2, L8)

Foram usados `report_area -hierarchy`, `report_reference -hierarchy` e os nomes de instância das netlists de 100 ns já publicados em [ppa_blocos.csv](../synthesis/ppa_blocos.csv). Os grupos de FF foram contados por módulo e prefixo do registrador. Cada `DFFARX1_HVT` ocupa 7,116032 µm². A área local de cada módulo, descontados os FF, fica na linha de lógica combinacional. Blocos de rodada usam a área hierárquica.

| Execução DC | SHA-256 netlist | SHA-256 SDF |
|---|---|---|
| `syn/log/ascon.dc.1q9KM1` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` |
| `syn/log/ascon_aead128.dc.KIpjgJ` | `39dc7b6443a6cc0b25a5109e360b3917d5504aca4654181dbc38ef4c05dd0445` | `67d49c480b803b9ee9da8b7d373aa59765c6bc59714a360ead06b6895b90b695` |

Os totais de atribuição fecham em 1.967 FF e 34.898,29 µm². Sob o critério de função predominante, 6.954,40 µm² correspondem ao algoritmo, 8.821,59 µm² à interface e 19.122,30 µm² à microarquitetura. O combinacional do controlador agrega preenchimento, handshake, controle de fases, separação de domínio e XOR da chave final. O relatório hierárquico dá uma única área para essa lógica. O CSV identifica a separação de domínio como algoritmo e deixa sua área individual vazia. A rodada da permutação de processamento pertence ao algoritmo. A segunda instância da rodada e a composição do inicializador dedicado entram em microarquitetura. A trinca pC/pS/pL da primeira rodada mede 4.849,32 µm² no AEAD128 e 4.859,49 µm² no legado.

**Chave duplicada.** Os 450 FF locais do inicializador incluem 320 de estado, 128 `key_s_reg_*` e dois de controle. O controlador possui mais 128 `key_s_reg_*`. A duplicação representa 910,85 µm² de FF no inicializador, antes da lógica de habilitação e distribuição.

**Estimativa de adaptação do v1.2.** A captura de chave e nonce soma 256 × 7,116032 = 1.821,70 µm². Um preenchimento combinacional compartilhado de 64 bits, com comprimento residual e indicação de último bloco já disponíveis, soma 221,36 µm² em portas equivalentes (11 INV, 8 NAND3, 72 AND2, 23 OR2, pelos custos de célula do relatório). A soma é 2.043,06 µm², elevando a estimativa do legado a 15.513,97 µm². O sequenciamento de um bloco extra, os buffers e o handshake de um adaptador completo ficam fora desse orçamento. A7 reutilizou os relatórios e dispensou novas execuções de GLS e SAIF.
