# A3 — Reset por operação

GLS a 100 ns com `GLS_RESET_EACH=1`, com o reset entre janelas SAIF. O legado repetiu 115,36770 µW e 727,55567 pJ/op, com 43,84890 µW e 276,52901 pJ/op na parcela dinâmica. No AEAD128, a potência total passou de 333,5190 para 331,4303 µW (−0,63%), e a dinâmica de 75,0759 para 74,8615 µW (−0,29%). A energia total passou de 2.186,20 para 2.172,51 pJ/op (−0,63%), e a dinâmica de 492,12 para 490,71 pJ/op (−0,29%). Execuções de potência disponíveis: `syn/log/ascon.power.WobbN1`, `syn/log/ascon_aead128.power.GbruMF`, `syn/log/ascon.power.iyGXxY`, `syn/log/ascon_aead128.power.Klfx9P`.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.1q9KM1` | `gls.7MmNB2` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` | `66a8ac04a9230e0550797806e93dba329a0c2ffa867d4aae18a1193201672ac9` |
| `ascon_aead128` | `ascon_aead128.dc.KIpjgJ` | `gls.Z6eF7U` | `39dc7b6443a6cc0b25a5109e360b3917d5504aca4654181dbc38ef4c05dd0445` | `67d49c480b803b9ee9da8b7d373aa59765c6bc59714a360ead06b6895b90b695` | `f9095a5d828afea969a3de88c3cdbb818f9692d031507121ec99eea9ec5ba09a` |
| `ascon` | `ascon.dc.1q9KM1` | `gls.tAIcfq` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` | `c2ea1c3d0d56b38ebe1cbadadfc491a01e7aa123fb68a2fcca48b13e4e711c22` |
| `ascon_aead128` | `ascon_aead128.dc.KIpjgJ` | `gls.tAIcfq` | `39dc7b6443a6cc0b25a5109e360b3917d5504aca4654181dbc38ef4c05dd0445` | `67d49c480b803b9ee9da8b7d373aa59765c6bc59714a360ead06b6895b90b695` | `4c8c1e5bb8ecb08b8311e0dfec3985fd3d27578e8688406eceb10a0189c4e385` |
