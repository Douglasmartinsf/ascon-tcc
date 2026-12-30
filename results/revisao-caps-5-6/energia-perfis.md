# A4 — Energia por perfil de carga

As execuções usam carga de saída de 45 fF e SDF convertido por `sim/tools/sdf_cond.py`, conforme o [relatório PPA](../synthesis/etapa-ppa.md#revisão-de-dezembro-de-2026).

A 10 MHz com reset por operação, o perfil curto soma 13.200 B de DA e 16.000 B de TC em 800 operações. Cada perfil longo usa uma operação determinística e os mesmos estímulos do ensaio de latência longa. A energia por bit divide a energia acumulada pelos bits úteis de TC.

| Perfil | v1.2 (pJ/bit) | AEAD128 (pJ/bit) | Razão da energia por operação |
|---|---:|---:|---:|
| Curto | 4,78418 | 13,92216 | 2,91× |
| 16 B de DA e 1.024 B de TC | 1,60526 | 3,84709 | 2,40× |
| 1.024 B de DA e 1.024 B de TC | 2,95137 | 7,19055 | 2,44× |

As execuções de potência constam no CSV sob `syn/log/`.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.VFdmo9` | `gls.uGxgWA` | `7cd3b07cbcc670d9f0e2e0556460fa2021300b3f225ef0ffe0f8b1827ca1d3d9` | `0e223bc34001ad36234c7cd290ae229bb81af58a39b6b63b3202e5a12286e952` | `7f0955d8153425af2d089b89ff55805df596594750957612a2369ab0b0878e52` |
| `ascon_aead128` | `ascon_aead128.dc.Eiq2d8` | `gls.uGxgWA` | `03b4d8cf6b6898ce2482441a905bf55dce9f16d37c3b2cc6e9de31e1d5c69ff3` | `c6c589708d4ae8fc1c82d681e9bd9fb84f46575596deca961684a5770a0a799f` | `3ff19cc3bfd76038f460a1bb492ff94246b494754a9904d78bd1c2693415b85e` |
| `ascon` | `ascon.dc.VFdmo9` | `gls.n9zICX` | `7cd3b07cbcc670d9f0e2e0556460fa2021300b3f225ef0ffe0f8b1827ca1d3d9` | `0e223bc34001ad36234c7cd290ae229bb81af58a39b6b63b3202e5a12286e952` | `dccbefbb139ab6b6492834b0ca144c9919cf13abcf0961d91df13317ac553bab` |
| `ascon_aead128` | `ascon_aead128.dc.Eiq2d8` | `gls.n9zICX` | `03b4d8cf6b6898ce2482441a905bf55dce9f16d37c3b2cc6e9de31e1d5c69ff3` | `c6c589708d4ae8fc1c82d681e9bd9fb84f46575596deca961684a5770a0a799f` | `e9c3dfa100429ed5ba282b5a31018f40d9367972f4a053e34874fe5b8dd017b3` |
| `ascon` | `ascon.dc.VFdmo9` | `gls.XX9ozQ` | `7cd3b07cbcc670d9f0e2e0556460fa2021300b3f225ef0ffe0f8b1827ca1d3d9` | `0e223bc34001ad36234c7cd290ae229bb81af58a39b6b63b3202e5a12286e952` | `bea8f15665baef334121b01ca015a536b7f5617bf0906dffbafafe05f4be62c2` |
| `ascon_aead128` | `ascon_aead128.dc.Eiq2d8` | `gls.XX9ozQ` | `03b4d8cf6b6898ce2482441a905bf55dce9f16d37c3b2cc6e9de31e1d5c69ff3` | `c6c589708d4ae8fc1c82d681e9bd9fb84f46575596deca961684a5770a0a799f` | `db9cfb5c4aecfafc1f10c90d7656b3bdf17c782b6d80f1a102d91cb99142aab7` |
