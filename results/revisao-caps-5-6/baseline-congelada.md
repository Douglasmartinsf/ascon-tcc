# A8 — Síntese da cópia congelada (J6)

`DC_RTL_SOURCE=frozen_v12 TOP_MODULE=ascon ./syn/run_dc.sh` verifica os 27 checksums da cópia congelada e analisa sua unidade de compilação pela filelist `syn/filelists/ascon_frozen_v12.f`. O SDC canônico ativo, 100 ns, biblioteca SAED32 HVT ss0p75v125c e `compile_ultra -no_autoungroup` são os mesmos da referência ativa. O primeiro registro do CSV corresponde à cópia congelada. Ambos os projetos têm o topo `ascon`.

| Execução DC | SHA-256 netlist | SHA-256 SDF |
|---|---|---|
| `syn/log/ascon.dc.cKG81n` | `3763939221587bf49739f5bed2469f18bf78fe18771146b376113ba529f2f731` | `3a327e2e3de58c9983f90e0cc4b742f1dcb7b2bd81f474b2edb4f352ff9b7761` |
| `syn/log/ascon.dc.1q9KM1` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` |

A cópia congelada mapeou para 13.465,82 µm², 5,08 µm² abaixo do legado ativo (−0,038%). Ambos apresentam 522 FF e WNS de +76,5434 ns. A8 usa contagens da síntese lógica. GLS e SAIF ficaram fora desse ensaio.
