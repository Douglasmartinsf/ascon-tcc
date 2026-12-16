# A6 — Sensibilidade à carga de fio

`DC_WIRE_LOAD=70000` força o mesmo modelo de topo. `DC_WIRE_LOAD=zero` remove a seleção automática e o modelo padrão da cópia em memória da biblioteca. O relatório de área confirma ausência de área de interconexão. As primeiras tentativas de zero caíram no modelo padrão ForQA, excluído do CSV. A potência é a estimativa de `power_default.rpt`, com atividade padrão do DC. Este ensaio não usou SAIF.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.kAJx9n` | — | `b1eb34e4d8a5679ff2d564c966e6c7a020d879a12478fd8bc6285ffa17cf4c5f` | `ef74690f5302faa40062c17e6a47c8863c0b0a9f13968ad33e7609101288ee88` | — |
| `ascon` | `ascon.dc.YTJtcU` | — | `a2e68147820fea52178621fb0e48b064677500543e8b1dc7b3e76e15887b91ba` | `0e7a642ef33bb791a7a559bc4a4d26c752fb5b4007352bcec45e5a13b7bc657f` | — |
| `ascon_aead128` | `ascon_aead128.dc.HfcE6y` | — | `3442681a5a6f716662049369987ddcd08e27a671bd5e6e760a43a9573017d05b` | `d1a46e2870b77bcbf817118896dc6eee95d69438191f75f43d3010de14533319` | — |
| `ascon_aead128` | `ascon_aead128.dc.qSFTY0` | — | `cb858fbb4b099691ae661fc0671e44df035e3f6b929f308587129e514525c06c` | `5c484f8ac87077580ee0eab08a6c530480dcdf769ee6626bf937078d3d731bab` | — |
