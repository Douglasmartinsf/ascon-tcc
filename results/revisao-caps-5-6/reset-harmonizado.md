# A3 — Reset por operação

As execuções usam carga de saída de 45 fF e SDF convertido por `sim/tools/sdf_cond.py`, conforme o [relatório PPA](../synthesis/etapa-ppa.md#revisão-de-dezembro-de-2026).

GLS a 100 ns com `GLS_RESET_EACH=1`, com o reset entre janelas SAIF. O legado já reseta a cada operação e repetiu 121,37 µW e 765,47 pJ/op, com 44,07 µW e 277,92 pJ/op na parcela dinâmica. No AEAD128, a potência total passou de 342,11 para 339,83 µW (−0,66%), e a dinâmica de 75,78 para 75,40 µW (−0,51%). A energia total passou de 2.242,44 para 2.227,55 pJ/op (−0,66%), e a dinâmica de 496,71 para 494,20 pJ/op (−0,51%). Execuções de potência: `ascon.power.lJ2MBb`, `ascon_aead128.power.aeLBG0`, `ascon.power.pbOcAX` e `ascon_aead128.power.T8Zvka`, em `syn/log/`.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.VFdmo9` | `gls.sPxF6G` | `7cd3b07cbcc670d9f0e2e0556460fa2021300b3f225ef0ffe0f8b1827ca1d3d9` | `0e223bc34001ad36234c7cd290ae229bb81af58a39b6b63b3202e5a12286e952` | `be81ede99a189ffb1415080f4069dbf4f7eafa3b321b7741192a48daa51cbeca` |
| `ascon_aead128` | `ascon_aead128.dc.Eiq2d8` | `gls.kLhg1H` | `03b4d8cf6b6898ce2482441a905bf55dce9f16d37c3b2cc6e9de31e1d5c69ff3` | `c6c589708d4ae8fc1c82d681e9bd9fb84f46575596deca961684a5770a0a799f` | `a9415013906b8b954582d11235943c51bcf9b36bae418bbd69e6ee9181959f57` |
| `ascon` | `ascon.dc.VFdmo9` | `gls.uGxgWA` | `7cd3b07cbcc670d9f0e2e0556460fa2021300b3f225ef0ffe0f8b1827ca1d3d9` | `0e223bc34001ad36234c7cd290ae229bb81af58a39b6b63b3202e5a12286e952` | `7f0955d8153425af2d089b89ff55805df596594750957612a2369ab0b0878e52` |
| `ascon_aead128` | `ascon_aead128.dc.Eiq2d8` | `gls.uGxgWA` | `03b4d8cf6b6898ce2482441a905bf55dce9f16d37c3b2cc6e9de31e1d5c69ff3` | `c6c589708d4ae8fc1c82d681e9bd9fb84f46575596deca961684a5770a0a799f` | `3ff19cc3bfd76038f460a1bb492ff94246b494754a9904d78bd1c2693415b85e` |
