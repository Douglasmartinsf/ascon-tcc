"""Prepara e confere a medição de latência para as cargas longas e GMU."""
import argparse
import csv
import ctypes
from pathlib import Path

from latency_table import aead128_model, check_outputs, read_pairs, read_rows, v12_eager_model, write_pairs


PAIRS = (
    (16, 16), (32, 32), (64, 64), (256, 256), (1024, 1024),
    (16, 64), (16, 256), (16, 1024), (1024, 16), (255, 257),
)
GMU_PAIRS = tuple(
    (profile, legacy, standard)
    for size in (16, 64, 1536)
    for profile, legacy, standard in (
        ("so_tc", (1, size), (0, size)),
        ("so_da", (size, 8), (size, 0)),
        ("da_igual_tc", (size, size), (size, size)),
    )
)
GLS_PROFILES = {"da16_tc1024": (16, 1024), "da1024_tc1024": (1024, 1024)}
KEY = bytes(range(16))
NONCE = bytes(range(16, 32))


def padded(data):
    return data + b"\x80" + bytes(7 - len(data) % 8)


def sv_bytes(data):
    return "'{" + ", ".join(f"8'h{byte:02x}" for byte in data) + "}"


def payload(length, first_byte):
    return bytes((first_byte + offset) % 256 for offset in range(length))


def write_legacy_vectors(run_dir, expected_bits, pairs):
    encrypt = ctypes.CDLL(str(run_dir / "reference_v12.so")).crypto_aead_encrypt
    encrypt.argtypes = (
        ctypes.c_void_p, ctypes.POINTER(ctypes.c_ulonglong),
        ctypes.c_char_p, ctypes.c_ulonglong, ctypes.c_char_p, ctypes.c_ulonglong,
        ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p,
    )
    encrypt.restype = ctypes.c_int
    lines = ["function void init_test_vectors();"]
    for index, (ad_len, pt_len) in enumerate(pairs):
        ad = payload(ad_len, 0x30)
        pt = payload(pt_len, 0x20)
        output = ctypes.create_string_buffer(pt_len + 16)
        output_len = ctypes.c_ulonglong()
        status = encrypt(output, ctypes.byref(output_len), pt, pt_len, ad, ad_len, None, NONCE, KEY)
        if status != 0 or output_len.value != len(output):
            raise ValueError(f"caso {index}: a cifra v1.2 de referência retornou dados inválidos")
        vector = f"test_vectors[{index}]"
        lines.extend((
            f"  {vector}.count = {index + 1};",
            f"  {vector}.key = 128'h{KEY.hex()};",
            f"  {vector}.nonce = 128'h{NONCE.hex()};",
            f"  {vector}.ad = {sv_bytes(padded(ad))};",
            f"  {vector}.pt = {sv_bytes(padded(pt))};",
            f"  {vector}.expected_ct = {expected_bits}'h{output.raw.hex()};",
        ))
    lines.append("endfunction")
    (run_dir / "test_vectors.sv").write_text("\n".join(lines) + "\n", encoding="ascii")


def prepare_copy(source, target, replacements):
    content = source.read_text(encoding="utf-8")
    for old, new, occurrences in replacements:
        if content.count(old) != occurrences:
            raise ValueError(f"{source.name}: número de ocorrências inesperado para {old!r}")
        content = content.replace(old, new)
    target.write_text(content, encoding="utf-8")


def prepare(project_dir, run_dir, gmu):
    pairs_v12 = tuple(legacy for _, legacy, _ in GMU_PAIRS) if gmu else PAIRS
    pairs_aead128 = tuple(standard for _, _, standard in GMU_PAIRS) if gmu else PAIRS
    max_bytes = max(max(pair) for pair in pairs_aead128)
    max_padded_pt_bits = (max(pt for _, pt in pairs_v12) // 8 + 1) * 64
    expected_bits = max_padded_pt_bits + 128
    write_pairs(run_dir / "pairs.txt", pairs_aead128)
    write_legacy_vectors(run_dir, expected_bits, pairs_v12)

    # As cópias ampliam apenas a capacidade dos vetores. As fontes e o
    # manifesto do fluxo PPA de referência continuam sendo reproduzíveis.
    prepare_copy(project_dir / "sim/tb/ascon_latency_tb.sv", run_dir / "ascon_latency_tb.sv", (
        ("VECTOR_COUNT = 800", f"VECTOR_COUNT = {len(pairs_v12)}", 1),
        ("[447:0]", f"[{expected_bits - 1}:0]", 2),
        ("[319:0]", f"[{max_padded_pt_bits - 1}:0]", 1),
        ("received_cipher[255:0]", f"received_cipher[{max_padded_pt_bits - 65}:0]", 2),
    ))
    aead128_replacements = [
        ("MAX_TRANSFERS = 17", f"MAX_TRANSFERS = {(max_bytes + 15) // 16}", 1),
    ]
    if gmu:
        max_cycles = max(aead128_model(ad, pt)[0] for ad, pt in pairs_aead128)
        aead128_replacements.append(("CASE_TIMEOUT = 2000", f"CASE_TIMEOUT = {max_cycles + 100}", 1))
    prepare_copy(project_dir / "sim/tb/ascon_aead128_latency_tb.sv",
                 run_dir / "ascon_aead128_latency_tb.sv", aead128_replacements)
    prepare_copy(project_dir / "sim/tools/latency_reference.c", run_dir / "latency_reference.c", (
        ("#define MAX_BYTES 256", f"#define MAX_BYTES {max_bytes}", 1),
    ))


def collect(run_dir, gmu):
    pairs = read_pairs(run_dir / "pairs.txt")
    legacy = read_rows(run_dir / "latency_v12.txt", 12)
    aead128 = read_rows(run_dir / "latency_aead128.txt", 10)
    cases = GMU_PAIRS if gmu else tuple(("", pair, pair) for pair in PAIRS)
    if tuple(pairs) != tuple(standard for _, _, standard in cases) or len(legacy) != len(cases) or len(aead128) != len(cases):
        raise ValueError("os testbenches não mediram todos os pares esperados")
    check_outputs(run_dir / "latency_aead128_actual.txt",
                  run_dir / "latency_aead128_expected.txt", len(pairs))
    rows = []
    for index, ((profile, (ad_v12, pt_v12), (ad, pt)), v12, modern) in enumerate(zip(cases, legacy, aead128)):
        case, count, ad_bytes, pt_bytes, ad_blocks, pt_blocks, total, *phases, passed = v12
        if (case, count, ad_bytes, pt_bytes, ad_blocks, pt_blocks, passed) != (
            index, index + 1, ad_v12, pt_v12, ad_v12 // 8 + 1, pt_v12 // 8 + 1, 1,
        ):
            raise ValueError(f"caso {index}: medição v1.2 inválida")
        if total != sum(phases):
            raise ValueError(f"caso {index}: contagem de fases v1.2 inválida")
        if tuple(modern[:3]) != (index, ad, pt):
            raise ValueError(f"caso {index}: medição AEAD128 inválida")
        modern_total = modern[5]
        if modern_total != sum(modern[6:]):
            raise ValueError(f"caso {index}: contagem de fases AEAD128 inválida")
        v12_model = v12_eager_model(ad_blocks, pt_blocks)
        modern_model, ad_model, pt_model = aead128_model(ad, pt)
        if gmu:
            for top, lengths, rtl, model in (
                ("ascon", (ad_v12, pt_v12), total, v12_model),
                ("ascon_aead128", (ad, pt), modern_total, modern_model),
            ):
                rows.append(dict(top=top, perfil=profile, bytes_da=lengths[0], bytes_tc=lengths[1],
                                 ciclos_rtl=rtl, ciclos_modelo=model, divergencia=rtl - model))
            continue
        if total != v12_model or (modern_total, modern[7], modern[8]) != (modern_model, ad_model, pt_model):
            raise ValueError(f"caso {index}: contagem de ciclos diverge do modelo")
        rows.append({
            "ad_bytes": ad,
            "pt_bytes": pt,
            "v12_cycles": total,
            "aead128_cycles": modern_total,
            "v12_pt_mbps_at_10mhz": f"{80 * pt / total:.4f}",
            "aead128_pt_mbps_at_10mhz": f"{80 * pt / modern_total:.4f}",
            "aead128_pt_throughput_gain_pct": f"{100 * (total / modern_total - 1):.2f}",
        })
    output = run_dir / ("latencia-gmu.csv" if gmu else "latency_long.csv")
    with output.open("w", encoding="ascii", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    print(output.read_text(encoding="ascii"), end="")
    if gmu and any(row["divergencia"] for row in rows):
        raise ValueError("a contagem RTL diverge do modelo")
    print(f"[LAT_LONG] PASS: {len(cases)} pares validados em ambos os núcleos")


def prepare_gls(project_dir, run_dir, profile):
    ad, pt = GLS_PROFILES[profile]
    padded_bits = (pt // 8 + 1) * 64
    write_legacy_vectors(run_dir, padded_bits + 128, ((ad, pt),))
    (run_dir / "gls_vectors.txt").write_text(
        f"1\n1 {ad} {pt} {KEY.hex()} {NONCE.hex()} {payload(ad, 0x30).hex()} {payload(pt, 0x20).hex()}\n",
        encoding="ascii",
    )
    prepare_copy(project_dir / "sim/tb/ascon_tb.sv", run_dir / "ascon_tb.sv", (
        ("VECTOR_COUNT = 800", "VECTOR_COUNT = 1", 1),
        ("[447:0]", f"[{padded_bits + 127}:0]", 2),
        ("[319:0]", f"[{padded_bits - 1}:0]", 1),
        ("received_cipher[255:0]", f"received_cipher[{padded_bits - 65}:0]", 2),
    ))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="action", required=True)
    prepare_parser = subparsers.add_parser("prepare")
    prepare_parser.add_argument("project_dir", type=Path)
    prepare_parser.add_argument("run_dir", type=Path)
    prepare_parser.add_argument("--gmu", action="store_true")
    collect_parser = subparsers.add_parser("collect")
    collect_parser.add_argument("run_dir", type=Path)
    collect_parser.add_argument("--gmu", action="store_true")
    gls_parser = subparsers.add_parser("prepare-gls")
    gls_parser.add_argument("project_dir", type=Path)
    gls_parser.add_argument("run_dir", type=Path)
    gls_parser.add_argument("profile", choices=GLS_PROFILES)
    args = parser.parse_args()
    if args.action == "prepare":
        prepare(args.project_dir, args.run_dir, args.gmu)
    elif args.action == "collect":
        collect(args.run_dir, args.gmu)
    else:
        prepare_gls(args.project_dir, args.run_dir, args.profile)
