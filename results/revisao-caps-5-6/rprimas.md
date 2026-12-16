# A9 — Primas V4

O checkout autorizado usa CC0 e o define V4 (64 bits e uma rodada por ciclo). O topo externo aplica o mesmo SDC às portas clk e rst e a mesma biblioteca SAED32. O núcleo inclui decifração, hash e XOF. Sua área é uma cota superior para um núcleo limitado à cifração. A síntese a 100 ns ocupou 15.897,47 µm² com 474 FF. A busca `syn/log/ascon_core.fmax.q0WDDn` usa o menor período amostrado com WNS ≥ 0. O CSV registra apenas os pontos consolidados. Ensaio sem GLS e SAIF.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon_core` | `ascon_core.dc.CBxYOq` | — | `d25e77d400e771a8818f58cd7223ded5bb76595c37331c1a424f9d1906b86098` | `b69d65ca0fc2c52c85b708c080854445d10fe56688eae6fcae390326384aef22` | — |
| `ascon_core` | `ascon_core.dc.iikNxJ` | — | `c21db94fac1de114c303f04db50846f8b9fce8ba90faa55a3f63b245f910f868` | `f1b7032adea7d39a27aada267eb31a924cdd8e2dc9abfc12aa56e1492cdafb67` | — |
