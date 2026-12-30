# A6 — Sensibilidade à carga de fio

`DC_WIRE_LOAD=70000` força o mesmo modelo de topo. `DC_WIRE_LOAD=zero` remove a seleção automática e o modelo padrão da cópia em memória da biblioteca.

| Modelo de fio | v1.2 (µm²) | AEAD128 (µm²) | Razão |
|---|---:|---:|---:|
| Automático (referência) | 14.080,59 | 35.776,11 | 2,54× |
| 70000 nos dois topos | 14.126,85 | 35.722,73 | 2,53× |
| Zero | 13.957,59 | 35.339,49 | 2,53× |

Este ensaio não usou GLS nem SAIF.

| Topo | DC em `syn/log/` | SHA-256 netlist | SHA-256 SDF |
|---|---|---|---|
| `ascon` | `ascon.dc.jwDYIB` | `a0b1341c4bd656b528166bf8f012f2347cd93ddb086bed8347e6f8ee9260d3c0` | `d22ed779d8d61ef1a19b33a2c3ad4560a7bf8fc391eb3291e17cc9b7e3da5492` |
| `ascon` | `ascon.dc.xClS7p` | `479df86a740b13716a05944e1bb08ec19dd961820d6e6ab80b048d292aa0f2a6` | `0fede7002871bb34006075972f6f6a60bc725a869431a9a928cf10192c79e2ef` |
| `ascon_aead128` | `ascon_aead128.dc.9MSZ38` | `35272a7eecdba46b48147e10759c643c2e1c0c6cb7a1dd6766de83a1bfc3d27d` | `5706aff5fe4aa63d2fc85bd2ee20d86f5555ce9564b9f7dc0f22e216b31430b1` |
| `ascon_aead128` | `ascon_aead128.dc.VRZsyW` | `d55e87099df4cfcb36b7eb0134d8c93ff7c97911006c1d812d1f93615f2677c5` | `b493fb8d6aa2874e0c4f9546c38e96d2a3aa1609165daada4be0396d5f9a9a50` |
