# A8 — Síntese da cópia congelada (J6)

`DC_RTL_SOURCE=frozen_v12 TOP_MODULE=ascon ./syn/run_dc.sh` verifica os 27 checksums da cópia congelada e analisa sua unidade de compilação pela filelist `syn/filelists/ascon_frozen_v12.f`. O SDC canônico ativo, 100 ns, biblioteca SAED32 HVT ss0p75v125c e `compile_ultra -no_autoungroup` são os mesmos da referência ativa. O primeiro registro do CSV corresponde à cópia congelada. Ambos os projetos têm o topo `ascon`.

| Topo | DC em `syn/log/` | SHA-256 netlist | SHA-256 SDF |
|---|---|---|---|
| `ascon` | `ascon.dc.Uozpjm` | `c8432da68f810c1bf29b8a7046adf01e6043a2c2d4d3d62865035c7fdd95b5e3` | `70ddbc144fd87757ced8c7d6be5306841a7fd421b9eca836fd32c98856cd1d7f` |
| `ascon` | `ascon.dc.VFdmo9` | `7cd3b07cbcc670d9f0e2e0556460fa2021300b3f225ef0ffe0f8b1827ca1d3d9` | `0e223bc34001ad36234c7cd290ae229bb81af58a39b6b63b3202e5a12286e952` |

A cópia congelada mapeou para 14.062,80 µm², 17,79 µm² abaixo do legado ativo (−0,13%). Ambos apresentam 522 FF. O WNS é de +76,946 ns na cópia congelada e de +75,871 ns no legado ativo. A8 usa contagens da síntese lógica. GLS e SAIF ficaram fora desse ensaio.
