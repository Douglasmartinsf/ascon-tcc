# A9 — Primas V4

O checkout autorizado usa CC0 e o define V4 (64 bits e uma rodada por ciclo). O topo externo aplica o mesmo SDC às portas clk e rst e a mesma biblioteca SAED32. O núcleo inclui decifração, hash e XOF. Sua área é uma cota superior para um núcleo limitado à cifração. A síntese a 100 ns ocupou 16.130,52 µm² com 474 FF. A busca `syn/log/ascon_core.fmax.ve8TaE` usa o menor período amostrado com WNS ≥ 0. Em nove pontos amostrados, o menor período com WNS ≥ 0 foi 16,4 ns (`ascon_core.dc.TWaiqP`), com WNS de +0,0001 ns, 18.396,72 µm² e três violações de transição máxima. O ponto de 16,5 ns viola setup por 0,003 ns. Ensaio sem GLS e SAIF.

| Topo | DC em `syn/log/` | SHA-256 netlist | SHA-256 SDF |
|---|---|---|---|
| `ascon_core` | `ascon_core.dc.0YQv5s` | `7ced98b16f5e7f946a6ec81751a672c7dad81b1e46dd2009226ced92b6e95cb3` | `42e2addfed0297360a2b91e91458e4bc8a1de973694659b1ee84cd8c008d4222` |
| `ascon_core` | `ascon_core.dc.zWlcBw` | `a7cc47ff0884daf40f8836599a30634f1bfb15a51e277dd368a1b0dfe3ee30da` | `b632d9fc9bb54a90c305ab6150562230d5a139a9b75bccbbc1dabc7ea5ac5cdf` |
| `ascon_core` | `ascon_core.dc.WnmyZX` | `2b0f2feca9ebbf348dd344a111bc62930d720b03bb710cb3bfd3ddd0d678df71` | `35edea6a8a3cc48a80f2e9dee4c27050323b3653acad41ca2ce0479d403e4a45` |
| `ascon_core` | `ascon_core.dc.hWw9QN` | `ba6269de3bc46aa9449ad65b5fab8a7bb4e7a7aacbd6982b5fec36704e2920d7` | `52423422f61a7ac81253815b0d435a485367cc1b3e16a3538df2bc7e69fc5e43` |
| `ascon_core` | `ascon_core.dc.luiYJW` | `9171848a8f1da6d2a8ea9a38f5cace138fd6737d5fef6ee340de96596589e2c4` | `bf89e81cb10b5b93efebc1c8f8693683923f2cc019983702c4e0abeee96c7db3` |
| `ascon_core` | `ascon_core.dc.HThmJM` | `fde28559a0c95b5239235ecdc6c54824d4952b9bd9a59365b376c2401147cd28` | `63d4a601d78ac87d7e3697db6fde79230b8e3cbcb262ef9301c2257c9bd930c2` |
| `ascon_core` | `ascon_core.dc.TWaiqP` | `5b0a8729c4a03f02f80d72e3a153a50c65b2f85ba7ff6e2d8a8b6e048b17a4bf` | `0ea77772fa3894a74c18fa75318460fda7645af54f9bf4b8238f5e3aed644323` |
| `ascon_core` | `ascon_core.dc.mJiWVS` | `14961c52f157fafdb71e000a301f125e30390df42bbbc0ba3637c5131bc91371` | `fe00b7700e9da983a278a68cb479239cc80b6963e5b36ce3518d82e312c0f8ed` |
| `ascon_core` | `ascon_core.dc.4m2X9I` | `4c173cd7c3946a73f577e64e7b807b4b20a49c60ebef84c824f7bb0d4fe87f76` | `d5ce367d8f9f75add1ed30608c3518c3278abbf2cc944eb15b263ced2b03290a` |
| `ascon_core` | `ascon_core.dc.at4jW6` | `bd917af080951a3abcc4874525fafb22f3b9a27c9d739e19525ee20c2f57b5fe` | `b3683cd7a24a3bfc6ce3e968ad6249204b8b73c4ca5fe27709f70a13c530f10d` |
