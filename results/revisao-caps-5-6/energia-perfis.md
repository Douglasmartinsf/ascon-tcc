# A4 — Energia por perfil de carga

A 10 MHz com reset por operação, o perfil curto soma 13.200 B de DA e 16.000 B de TC em 800 operações. Cada perfil longo usa uma operação determinística e os mesmos estímulos do ensaio de latência longa. A energia por bit divide a energia acumulada pelos bits úteis de TC. O AEAD128 passou as duas GLS longas e registrou 3,74984 e 7,01333 pJ/bit, frente a 1,50240 e 2,83163 pJ/bit do legado. No perfil curto, o legado registrou 4,54722 pJ/bit e o AEAD128, 13,57819 pJ/bit. As execuções de potência constam no CSV sob `syn/log/`.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.1q9KM1` | `gls.tAIcfq` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` | `c2ea1c3d0d56b38ebe1cbadadfc491a01e7aa123fb68a2fcca48b13e4e711c22` |
| `ascon_aead128` | `ascon_aead128.dc.KIpjgJ` | `gls.tAIcfq` | `39dc7b6443a6cc0b25a5109e360b3917d5504aca4654181dbc38ef4c05dd0445` | `67d49c480b803b9ee9da8b7d373aa59765c6bc59714a360ead06b6895b90b695` | `4c8c1e5bb8ecb08b8311e0dfec3985fd3d27578e8688406eceb10a0189c4e385` |
| `ascon` | `ascon.dc.1q9KM1` | `gls.VjOCp0` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` | `80725fb43c0777953b9c08028aefce415e85e81c1fef59d4e09077b4245c6ae6` |
| `ascon_aead128` | `ascon_aead128.dc.KIpjgJ` | `gls.VjOCp0` | `39dc7b6443a6cc0b25a5109e360b3917d5504aca4654181dbc38ef4c05dd0445` | `67d49c480b803b9ee9da8b7d373aa59765c6bc59714a360ead06b6895b90b695` | `47d6d031e75b888b9d18bb294a2d1a8a14c3df527a59ca21f318611c468a2be2` |
| `ascon` | `ascon.dc.1q9KM1` | `gls.8glR7f` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` | `8dafedf6110cdac35955c704778185879b5285635bd51158179030a7d2195838` |
| `ascon_aead128` | `ascon_aead128.dc.KIpjgJ` | `gls.8glR7f` | `39dc7b6443a6cc0b25a5109e360b3917d5504aca4654181dbc38ef4c05dd0445` | `67d49c480b803b9ee9da8b7d373aa59765c6bc59714a360ead06b6895b90b695` | `f29171d2774ec69d76a9abb33adffb70b5ac7516c6933198693edf5b94e6322f` |
