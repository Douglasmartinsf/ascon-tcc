# A1 — GLS com estímulo do SDC

Com `GLS_STIMULUS=sdc`, as entradas funcionais são apresentadas 1 ns após a subida. O legado usa uma cópia patcheada e aguarda a baixa do pulso anterior de conclusão de TC. O AEAD128 usa um define e preserva a leitura das saídas na descida. Os números de setup e hold contam mensagens emitidas pelo VCS, inclusive checagens condicionais do mesmo registrador.

O legado passou 800/800 a 100 ns. A 20 ns passou 649/800 e registrou 558 mensagens de setup. A 17,9 ns, o legado registrou 2.400 mensagens de setup e teve timeout antes de validar uma operação. A 12,2 ns, o AEAD128 completou 800 janelas sem validar uma operação e registrou 19.185 mensagens de setup. Esses pontos reprovados registraram zero mensagens de hold.

A primeira tentativa do produtor legado a +1 ns perdeu a referência do pulso de conclusão após 256 operações a 100 ns (`gls.Gg0lKx`). O diagnóstico de uma operação (`gls.J6pJrQ`, `gls.RPty8P`) mostrou um pulso anterior ainda alto após a retirada de valid. Duas tentativas legadas obsoletas foram encerradas (`gls.7oM0Bh`, `gls.4TzbWM`).

Em 20 ns, as sínteses incrementais `ascon.dc.Zb4hwI` e `ascon_aead128.dc.Yc7oT2` produziram netlist e SDF, mas o cálculo de área no runner interrompeu a aprovação. A alternativa de transição máxima de 0,8 ns manteve DRVs sob o novo limite. Formality foi executado nas remapeadas válidas. Os IDs FM foram `syn/log/ascon.fm.x8QJYO`, `syn/log/ascon.fm.wuc05B`, `syn/log/ascon_aead128.fm.QNy4uv`, `syn/log/ascon_aead128.fm.7t0jKY`.

| Topo | DC em `syn/log/` | GLS em `sim/work/` | SHA-256 netlist | SHA-256 SDF | SHA-256 SAIF |
|---|---|---|---|---|---|
| `ascon` | `ascon.dc.KmqvN9` | `gls.UnqdGx` | `36f5d2b798fa31eeb13f28a9c2e04de80d4d05969c3a0a87b3d3b10239d50dd3` | `8e11036f5a4549b69f18a8fae38403a5b97473a08bdfdfa943255d8cd8546e84` | `af1ac9de8c0b033ad404ca739cca85cb07366b12322eff3415ce3bb2823e9cfe` |
| `ascon` | `ascon.dc.4a67sK` | `gls.bESXOX` | `2acb5be43c5e1eb8b13640288622f520dbf080afb29163a730bc279f51f3e6db` | `671ea845ac8225be429f8cf7a2785558f3ef87a705a34f86279fa4dae69ade6e` | `4ad066336327f282a3ba17ab90fdfa45430993d4eed2f85d856db0e048d430d4` |
| `ascon` | `ascon.dc.1q9KM1` | `gls.wYfxuF` | `d534fa5dc8b1875f1f319d6b24ba423578be45bb08d848a02db1e7900b6f348a` | `c260d09e31ae4bbfd52c9635615954d768dfe25981eaa32c28590ca90013cf24` | `1ecc159c5bf2e6faffa93dd882ebd4d792b9537ab5f37b719334c0542efb06e2` |
| `ascon_aead128` | `ascon_aead128.dc.xyTWuT` | `gls.n7PZSb` | `235dcd75e6cc5467009ad84067ca6a080ec445058207dce7f53ba7abab627127` | `5bb9e4e350d8f23e7c24b7f0bf7930509fc617d1c8ca8a387b398d5d3acfcbdb` | — |
| `ascon_aead128` | `ascon_aead128.dc.hjsdiQ` | `gls.RotCXP` | `9f8325a4a109628f47cb8da2d88e422094d12d85a9e79476213cafee94754eb0` | `d181e79c2182898e7c6a595dab118fadd0f5ec146a36cebcba3040c28289450f` | `0d972b931e821914776457c023ef80675d9fe70e3bc6b0889b7497265a2ea587` |
| `ascon_aead128` | `ascon_aead128.dc.KIpjgJ` | `gls.ImYKUI` | `39dc7b6443a6cc0b25a5109e360b3917d5504aca4654181dbc38ef4c05dd0445` | `67d49c480b803b9ee9da8b7d373aa59765c6bc59714a360ead06b6895b90b695` | — |
| `ascon` | `ascon.dc.mVGGaG` | `revisao_drv.G6vpbm/gls.SpRa6h` | `a54cfe2775b7d5bbb9859e40eb2bb3749ff3af1d617e36e17d38ba0dc97f15a0` | `c545335e6b0c7ec443d69ef9623ddfcc09c471426a50f62d78590d74fa045cd8` | — |
| `ascon` | `ascon.dc.fm47NH` | `revisao_drv.oW9Z8L/gls.K7eAu3` | `6cadc333b6ca28af59a9004affa72b15f48e0c98f3418c454d00034a5d3f70fd` | `790d8bfb2a703b884ceb0c56b85bcaadf35c9afc8ed00f1fd809e4f24abc304b` | `744d17a94c139f34da1703914c7c65955c205a87bea584a8111d551eefbaf380` |
| `ascon_aead128` | `ascon_aead128.dc.1CjrIf` | `revisao_drv.AkPAVv/gls.RJhUhu` | `27c337d94a638fbb13990f7ba646cd226e26367c57f4c1ae03607f4c8248fedc` | `d025f6d99c4403ec6f1432f60809c79ef12d67789b76abd00c8da14990f79516` | — |
| `ascon_aead128` | `ascon_aead128.dc.qsH2cY` | `revisao_drv.3B2uGv/gls.hu2TEl` | `76cead9fe90cfd9780353b127b3c2a434118e2ae91db78d053e2cc84797f8f58` | `ebbc1d316dfc49c4b028a85b092f15783d29a57bb2961bdf73bb0bcfec32dfa8` | — |
