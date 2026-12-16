# A9 — Primas V4

O checkout autorizado usa CC0 e o define V4 (64 bits e uma rodada por ciclo). O topo externo aplica o mesmo SDC às portas clk e rst e a mesma biblioteca SAED32. O núcleo inclui decifração, hash e XOF. Sua área é uma cota superior para um núcleo limitado à cifração. A síntese a 100 ns ocupou 15.897,47 µm² com 474 FF. A busca `syn/log/ascon_core.fmax.q0WDDn` usa o menor período amostrado com WNS ≥ 0. Em nove pontos amostrados, o menor período com WNS ≥ 0 foi 16,7 ns (ascon_core.dc.SJWu45), com WNS de +0,000564575 ns, 18.501,68 µm² e quatro violações de transição máxima. Ensaio sem GLS e SAIF.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon_core` | `ascon_core.dc.CBxYOq` | — | `d25e77d400e771a8818f58cd7223ded5bb76595c37331c1a424f9d1906b86098` | `b69d65ca0fc2c52c85b708c080854445d10fe56688eae6fcae390326384aef22` | — |
| `ascon_core` | `ascon_core.dc.hKppOw` | — | `9839af41a4b532b645c9f9f1b85605cc55b75e0eb9811e9dec9bdb4aa310b4b6` | `2b411fbada5a162b3901b4e584bded95cf057b292d188454996afb3d6938c0a2` | — |
| `ascon_core` | `ascon_core.dc.LcLoC6` | — | `fdd937e407446313d28df02f04434e3e006a4a140e24c83bda4e04617f4db0db` | `b06074f011153d0fefbf5242c027e33a45b45234d36522f040b3436ef6099d59` | — |
| `ascon_core` | `ascon_core.dc.ouJLT5` | — | `76ff5ed935ed460cdd6b23af202cc615bd973161de0366fe5a81b9a881ccf3f8` | `7c4d83e09bc406a6d1da4485263f41f584883c0cf073cb41b1ef08b1e48c3cbe` | — |
| `ascon_core` | `ascon_core.dc.lHLW2e` | — | `e86d28b139c8d5658c80b68b40733d76bcb6c2202c4becf4797120409718f030` | `0c44067393fe0423619f9ec380aea8d68c62282e001827608e93bd6b6efc7227` | — |
| `ascon_core` | `ascon_core.dc.SJWu45` | — | `011483d2bbd365e91cb674aaf6d1082f4df9f5e54d92531207f4a72e7d698ac7` | `a6731335d316ba75eb06547ba98dad85fd0042fea1492987bb001a48019f0f85` | — |
| `ascon_core` | `ascon_core.dc.sm8JkF` | — | `e604dd391ec50d4f124db544c082ade553c41589b5665e721723b890e8529df2` | `4896c8afee3d146cc6e43fb649b8c25a8677c2caa2be91c2f43ff7ff60502e7f` | — |
| `ascon_core` | `ascon_core.dc.SwRyTO` | — | `8fb31761e59f573fb35c1d575db326f8762331897b3ec322273e892802d6fcf5` | `a9456b68ee7104b41a2196895beafc92fa6d9e1f0f123390752f96aae0817424` | — |
| `ascon_core` | `ascon_core.dc.3Y5WUZ` | — | `79ba3043b82854b7d8f5bfef75f377472ae536e2c9b54fe60903c37ca55136fc` | `a549a3389122e4a7c7d0cfc37cfdf932d2ce46b680316c425f8431fa428b9c6d` | — |
| `ascon_core` | `ascon_core.dc.iikNxJ` | — | `c21db94fac1de114c303f04db50846f8b9fce8ba90faa55a3f63b245f910f868` | `f1b7032adea7d39a27aada267eb31a924cdd8e2dc9abfc12aa56e1492cdafb67` | — |
