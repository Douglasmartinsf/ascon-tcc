# A1 — GLS com estímulo do SDC

As execuções usam carga de saída de 45 fF e SDF convertido por `sim/tools/sdf_cond.py`, conforme o [relatório PPA](../synthesis/etapa-ppa.md#revisão-de-dezembro-de-2026).

Com `GLS_STIMULUS=sdc`, as entradas funcionais são apresentadas 1 ns após a subida. O legado usa uma cópia patcheada e aguarda a baixa do pulso anterior de conclusão de TC. O AEAD128 usa um define e preserva a leitura das saídas na descida. Os números de setup e hold contam mensagens emitidas pelo VCS, inclusive checagens condicionais do mesmo registrador.

| Netlist | Entradas 1 ns após a subida | Entradas na descida |
|---|---|---|
| v1.2, 100 ns | 800/800 | 800/800 |
| v1.2, 20 ns | 800/800 | 800/800 |
| v1.2, 18 ns | 800/800 | 800/800 |
| AEAD128, 100 ns | 800/800 | 800/800 |
| AEAD128, 20 ns | 800/800 | reprovada, 111 mensagens de setup |
| AEAD128, 12,5 ns | 800/800 | não executada |

As execuções aprovadas não registraram mensagens de setup ou hold. As duas de 100 ns com entradas na descida são as de referência e constam em [ppa.csv](../synthesis/ppa.csv). A janela média do legado a 100 ns passa de 63,07 para 67,15 períodos com o estímulo em +1 ns, pois o produtor espera o próximo instante de aplicação depois de observar as conclusões.

**AEAD128 a 20 ns com entradas na descida.** A simulação excedeu o tempo de espera na primeira operação. As 111 mensagens ocorreram em uma única borda, em 37 registradores da permutação do inicializador. Na análise estática da mesma netlist, o pior caminho das entradas até esses registradores tem folga de +2,87 ns com o atraso de entrada de 1 ns do SDC e de −6,13 ns com 10 ns, equivalente à aplicação na descida. A falha é compatível com o orçamento de entrada da síntese.

**Variantes com limite de transição de 0,8 ns.** As duas variantes de 20 ns e a do AEAD128 a 12,5 ns passaram 800/800. A do v1.2 a 18 ns não atende setup na síntese (WNS de −0,568 ns) e passou 726/800, com 222 mensagens de setup. A contagem de violações de transição das variantes usa o limite de 0,8 ns, mais restritivo. O Formality não foi repetido para essas variantes nesta rodada.

**Resultados anteriores.** Antes da conversão do SDF, o legado passava 649/800 a 20 ns, e as duas netlists de menor período não validavam nenhuma operação. Com o SDF convertido, essas mesmas netlists passaram 800/800, sem violações. As falhas vinham da anotação dos arcos por borda.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.z3vVFK` | `gls.BwkP3t` | `5ace42c2ecc393ee32434ab48961215f87ee4ac5137bb74bf8f3d3be61200f08` | `899791d7dd712605455f694ecd8ef1404894f8b4b1cb5a3905f9e7444794e155` | `44eacbba125d7bd07d4c07273c97a40d14dcc5f85cfc177adeb0cbb4ca83f650` |
| `ascon` | `ascon.dc.k41JbQ` | `gls.X3ihMW` | `64c8c8161c5f3cad5cd31895a567b987ba1f79bf1136d7843767e3431541a896` | `26d30081a7c478971ebdac375403ef87b8b8a915ca9b00b05eb2ba311a10e09a` | `11ba5b1deabf91735aceb2dfbcfd52f85a133b96041c93a58929153130ad1533` |
| `ascon` | `ascon.dc.VFdmo9` | `gls.U1VE3D` | `7cd3b07cbcc670d9f0e2e0556460fa2021300b3f225ef0ffe0f8b1827ca1d3d9` | `0e223bc34001ad36234c7cd290ae229bb81af58a39b6b63b3202e5a12286e952` | `9aa6674d72f3930c8c32d7bcc27f6fa91efc868388b609f6f9b25ea53fdb0fd6` |
| `ascon_aead128` | `ascon_aead128.dc.T9cQeu` | `gls.BwkP3t` | `36d184c463dbd3cc37c5cab7e5f7e11abe8b56a4eae826f6eb862ae5ce5df5a8` | `26ec6bbad9739f191a379ac78c01cb073203d1a4e989756a6a51a2f540237afa` | `4f1b4e7dd3d00b4c70f147d008fa813859d7d65d6482b129f5ef58d8faf0e072` |
| `ascon_aead128` | `ascon_aead128.dc.fiRHL2` | `gls.nbwkgx` | `198c93040d858c7f6727a8356382f195243bec9955caf4c9363a3825dc620ad4` | `22a4f7d9e9785da6039805392042fdfae92b09ee26058bf7b0e19a1b5b186565` | `4207f51aed2a4d1043dae12f0ade7db1cb0b399409ec83f35cad8cb8512d6f6a` |
| `ascon_aead128` | `ascon_aead128.dc.Eiq2d8` | `gls.U1VE3D` | `03b4d8cf6b6898ce2482441a905bf55dce9f16d37c3b2cc6e9de31e1d5c69ff3` | `c6c589708d4ae8fc1c82d681e9bd9fb84f46575596deca961684a5770a0a799f` | `a9c378657bddfd46ff52aa91b6520524cc1f62bd7946bd8fe4f28d9a95f4ee43` |
| `ascon` | `ascon.dc.WSOuKt` | `gls.YWKr5U` | `6df6561fc28e7fb344388d6e833fdb12784ca9786803c91f19276312aae079ee` | `484c5ad940bcddd92c364c056db00f50e5db75ee981cd47aa795c957f906ff3f` | `76c5caaf9688f1ecfb650598f38911073c72ca4efd79eb83c45463a2357525cd` |
| `ascon` | `ascon.dc.zX35tx` | `gls.p6gjJA` | `46ce6164670509c79a4fdc1f0609ac14354ef9cb7d4a5d9493eccf7f5068ae17` | `52d2885687deb366eba01eeb39ab03a725af423c95c80163059a6b4123ae509d` | — |
| `ascon_aead128` | `ascon_aead128.dc.cjp9do` | `gls.gD7lCW` | `c2aef1ca9c2f9714eae0b7599b212425419b4ff1f2600d34ca175143640b5920` | `4d625a7ae45e4da1cdc380791614d406fb1b208e9254c9b4ba45d1334e5a1e5d` | `b63702a2b875b31697ba4ec90b5b9d441990c83c118748512db2cbd4c20ce8bb` |
| `ascon_aead128` | `ascon_aead128.dc.kVz398` | `gls.x2yxtR` | `6f66a21a123f08238f53e4e932b08b1e96ae6e9a4f1d2617da4ac8d9e25363e3` | `bfe0dd7bf3d95f7ac0af61dd08c3a8d2b90d76ca7a918a9a41e2469cc3dc145f` | `093778ee8ad4b46137e0d27dd5a7ceb4e2b1a11a3d6f4d772790cbd508aa99ba` |
| `ascon` | `ascon.dc.z3vVFK` | `gls.nXAZDL` | `5ace42c2ecc393ee32434ab48961215f87ee4ac5137bb74bf8f3d3be61200f08` | `899791d7dd712605455f694ecd8ef1404894f8b4b1cb5a3905f9e7444794e155` | `d18ba8ee92cd421f0e9f7ccf566c9ee6f2b652a144fa70adf71602ef4d3c2aad` |
| `ascon_aead128` | `ascon_aead128.dc.T9cQeu` | `gls.nXAZDL` | `36d184c463dbd3cc37c5cab7e5f7e11abe8b56a4eae826f6eb862ae5ce5df5a8` | `26ec6bbad9739f191a379ac78c01cb073203d1a4e989756a6a51a2f540237afa` | — |
| `ascon` | `ascon.dc.k41JbQ` | `gls.T9uIZS` | `64c8c8161c5f3cad5cd31895a567b987ba1f79bf1136d7843767e3431541a896` | `26d30081a7c478971ebdac375403ef87b8b8a915ca9b00b05eb2ba311a10e09a` | `0fb77b29b740fcfca8a3486a720a820329b151223b5679e1956df502f12837be` |
