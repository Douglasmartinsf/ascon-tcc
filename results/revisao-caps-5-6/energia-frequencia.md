# A2 — Potência e energia por frequência

Aplica `syn/run_power.sh` ao SAIF de uma GLS aprovada. A potência de relógio é o total do grupo `clock_network`. A energia por operação é potência em µW × duração média da janela em ns × 0,001. Os pontos de 100 ns usam a regra comum de referência. Campos vazios indicam ausência de uma medição de potência validada. Execuções DC de potência disponíveis: `syn/log/ascon.power.WobbN1`, `syn/log/ascon_aead128.power.GbruMF`.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.KmqvN9` | `gls.UnqdGx` | `36f5d2b798fa31eeb13f28a9c2e04de80d4d05969c3a0a87b3d3b10239d50dd3` | `8e11036f5a4549b69f18a8fae38403a5b97473a08bdfdfa943255d8cd8546e84` | `af1ac9de8c0b033ad404ca739cca85cb07366b12322eff3415ce3bb2823e9cfe` |
| `ascon` | `ascon.dc.4a67sK` | `gls.bESXOX` | `2acb5be43c5e1eb8b13640288622f520dbf080afb29163a730bc279f51f3e6db` | `671ea845ac8225be429f8cf7a2785558f3ef87a705a34f86279fa4dae69ade6e` | `4ad066336327f282a3ba17ab90fdfa45430993d4eed2f85d856db0e048d430d4` |
| `ascon_aead128` | `ascon_aead128.dc.xyTWuT` | `gls.n7PZSb` | `235dcd75e6cc5467009ad84067ca6a080ec445058207dce7f53ba7abab627127` | `5bb9e4e350d8f23e7c24b7f0bf7930509fc617d1c8ca8a387b398d5d3acfcbdb` | — |
| `ascon_aead128` | `ascon_aead128.dc.hjsdiQ` | `gls.RotCXP` | `9f8325a4a109628f47cb8da2d88e422094d12d85a9e79476213cafee94754eb0` | `d181e79c2182898e7c6a595dab118fadd0f5ec146a36cebcba3040c28289450f` | `0d972b931e821914776457c023ef80675d9fe70e3bc6b0889b7497265a2ea587` |
| `ascon` | `ascon.dc.1q9KM1` | `gls.7MmNB2` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` | `66a8ac04a9230e0550797806e93dba329a0c2ffa867d4aae18a1193201672ac9` |
| `ascon_aead128` | `ascon_aead128.dc.KIpjgJ` | `gls.Z6eF7U` | `39dc7b6443a6cc0b25a5109e360b3917d5504aca4654181dbc38ef4c05dd0445` | `67d49c480b803b9ee9da8b7d373aa59765c6bc59714a360ead06b6895b90b695` | `f9095a5d828afea969a3de88c3cdbb818f9692d031507121ec99eea9ec5ba09a` |
