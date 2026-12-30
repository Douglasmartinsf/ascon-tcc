# A2 — Potência e energia por frequência

As execuções usam carga de saída de 45 fF e SDF convertido por `sim/tools/sdf_cond.py`, conforme o [relatório PPA](../synthesis/etapa-ppa.md#revisão-de-dezembro-de-2026).

Aplica `syn/run_power.sh` ao SAIF de uma GLS aprovada. A potência de relógio é o total do grupo `clock_network`. A energia por operação é potência em µW × duração média da janela em ns × 0,001. Os pontos de 100 ns usam a regra comum de referência.

| Condição | v1.2 (pJ/op) | AEAD128 (pJ/op) | Razão |
|---|---:|---:|---:|
| 10 MHz | 765,5 | 2.242,4 | 2,93× |
| 50 MHz | 421,1 | 846,8 | 2,01× |
| Menores períodos (18,0 e 12,5 ns) | 448,0 | 748,7 | 1,67× |

O estímulo não é o mesmo em todos os pontos. A 20 e 18 ns, o legado usa entradas na descida (`gls.nXAZDL`, `gls.T9uIZS`), porque o produtor em +1 ns espera um ciclo a mais por conclusão e alonga a janela em cerca de 6%. O AEAD128 usa entradas 1 ns após a subida (`gls.BwkP3t`, `gls.nbwkgx`), pois reprova com entradas na descida a 20 ns. No AEAD128, a janela não muda com o estímulo a 100 ns. Com o mesmo estímulo em +1 ns nos dois núcleos, as razões são 2,79× a 10 MHz, 1,95× a 50 MHz e 1,62× nos menores períodos.

O ponto de 10 MHz com estímulo em +1 ns usa a simulação `gls.U1VE3D`, com as mesmas netlists de 100 ns:

| Topo | Potência em `syn/log/` | Dinâmica (µW) | Fuga (µW) | Janela média (períodos) | Energia total (pJ/op) | Energia dinâmica (pJ/op) |
|---|---|---:|---:|---:|---:|---:|
| `ascon` | `ascon.power.VPkbzl` | 42,32 | 77,35 | 67,15 | 803,6 | 284,2 |
| `ascon_aead128` | `ascon_aead128.power.cQnzvj` | 75,94 | 266,32 | 65,55 | 2.243,4 | 497,8 |

As linhas de `ascon.dc.WSOuKt` e `ascon_aead128.dc.cjp9do` são as variantes de 20 ns com limite de transição de 0,8 ns, com estímulo em +1 ns nos dois núcleos: 437,6 e 859,4 pJ/op. São outros mapeamentos e não substituem os pontos da tabela.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.z3vVFK` | `gls.nXAZDL` | `5ace42c2ecc393ee32434ab48961215f87ee4ac5137bb74bf8f3d3be61200f08` | `899791d7dd712605455f694ecd8ef1404894f8b4b1cb5a3905f9e7444794e155` | `d18ba8ee92cd421f0e9f7ccf566c9ee6f2b652a144fa70adf71602ef4d3c2aad` |
| `ascon` | `ascon.dc.k41JbQ` | `gls.T9uIZS` | `64c8c8161c5f3cad5cd31895a567b987ba1f79bf1136d7843767e3431541a896` | `26d30081a7c478971ebdac375403ef87b8b8a915ca9b00b05eb2ba311a10e09a` | `0fb77b29b740fcfca8a3486a720a820329b151223b5679e1956df502f12837be` |
| `ascon_aead128` | `ascon_aead128.dc.T9cQeu` | `gls.BwkP3t` | `36d184c463dbd3cc37c5cab7e5f7e11abe8b56a4eae826f6eb862ae5ce5df5a8` | `26ec6bbad9739f191a379ac78c01cb073203d1a4e989756a6a51a2f540237afa` | `4f1b4e7dd3d00b4c70f147d008fa813859d7d65d6482b129f5ef58d8faf0e072` |
| `ascon_aead128` | `ascon_aead128.dc.fiRHL2` | `gls.nbwkgx` | `198c93040d858c7f6727a8356382f195243bec9955caf4c9363a3825dc620ad4` | `22a4f7d9e9785da6039805392042fdfae92b09ee26058bf7b0e19a1b5b186565` | `4207f51aed2a4d1043dae12f0ade7db1cb0b399409ec83f35cad8cb8512d6f6a` |
| `ascon` | `ascon.dc.WSOuKt` | `gls.YWKr5U` | `6df6561fc28e7fb344388d6e833fdb12784ca9786803c91f19276312aae079ee` | `484c5ad940bcddd92c364c056db00f50e5db75ee981cd47aa795c957f906ff3f` | `76c5caaf9688f1ecfb650598f38911073c72ca4efd79eb83c45463a2357525cd` |
| `ascon_aead128` | `ascon_aead128.dc.cjp9do` | `gls.gD7lCW` | `c2aef1ca9c2f9714eae0b7599b212425419b4ff1f2600d34ca175143640b5920` | `4d625a7ae45e4da1cdc380791614d406fb1b208e9254c9b4ba45d1334e5a1e5d` | `b63702a2b875b31697ba4ec90b5b9d441990c83c118748512db2cbd4c20ce8bb` |
| `ascon` | `ascon.dc.VFdmo9` | `gls.sPxF6G` | `7cd3b07cbcc670d9f0e2e0556460fa2021300b3f225ef0ffe0f8b1827ca1d3d9` | `0e223bc34001ad36234c7cd290ae229bb81af58a39b6b63b3202e5a12286e952` | `be81ede99a189ffb1415080f4069dbf4f7eafa3b321b7741192a48daa51cbeca` |
| `ascon_aead128` | `ascon_aead128.dc.Eiq2d8` | `gls.kLhg1H` | `03b4d8cf6b6898ce2482441a905bf55dce9f16d37c3b2cc6e9de31e1d5c69ff3` | `c6c589708d4ae8fc1c82d681e9bd9fb84f46575596deca961684a5770a0a799f` | `a9415013906b8b954582d11235943c51bcf9b36bae418bbd69e6ee9181959f57` |
