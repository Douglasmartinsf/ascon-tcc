"""Prepara e confere a medição de latência com entradas de até 1 024 bytes."""
import argparse
import csv
import ctypes
from pathlib import Path

from latency_table import aead128_model, check_outputs, read_pairs, read_rows, v12_eager_model, write_pairs


PAIRS = (
    (16, 16), (32, 32), (64, 64), (256, 256), (1024, 1024),
    (16, 64), (16, 256), (16, 1024), (1024, 16), (255, 257),
)
KEY = bytes(range(16))
NONCE = bytes(range(16, 32))


def padded(data):
    return data + b"\x80" + bytes(7 - len(data) % 8)


def sv_bytes(data):
    return "'{" + ", ".join(f"8'h{byte:02x}" for byte in data) + "}"


def write_legacy_vectors(run_dir, expected_bits):
    encrypt = ctypes.CDLL(str(run_dir / "reference_v12.so")).crypto_aead_encrypt
    encrypt.argtypes = (
        ctypes.c_void_p, ctypes.POINTER(ctypes.c_ulonglong),
        ctypes.c_char_p, ctypes.c_ulonglong, ctypes.c_char_p, ctypes.c_ulonglong,
        ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p,
    )
    encrypt.restype = ctypes.c_int
    lines = ["function void init_test_vectors();"]
    for index, (ad_len, pt_len) in enumerate(PAIRS):
        ad = bytes((0x30 + offset) % 256 for offset in range(ad_len))
        pt = bytes((0x20 + offset) % 256 for offset in range(pt_len))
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


def prepare(project_dir, run_dir):
    max_bytes = max(max(pair) for pair in PAIRS)
    max_padded_pt_bits = (max(pt for _, pt in PAIRS) // 8 + 1) * 64
    expected_bits = max_padded_pt_bits + 128
    write_pairs(run_dir / "pairs.txt", PAIRS)
    write_legacy_vectors(run_dir, expected_bits)

    # As cópias ampliam apenas a capacidade dos vetores. As fontes e o
    # manifesto do fluxo PPA de referência continuam sendo reproduzíveis.
    prepare_copy(project_dir / "sim/tb/ascon_latency_tb.sv", run_dir / "ascon_latency_tb.sv", (
        ("VECTOR_COUNT = 800", f"VECTOR_COUNT = {len(PAIRS)}", 1),
        ("[447:0]", f"[{expected_bits - 1}:0]", 2),
        ("[319:0]", f"[{max_padded_pt_bits - 1}:0]", 1),
        ("received_cipher[255:0]", f"received_cipher[{max_padded_pt_bits - 65}:0]", 2),
    ))
    prepare_copy(project_dir / "sim/tb/ascon_aead128_latency_tb.sv",
                 run_dir / "ascon_aead128_latency_tb.sv", (
        ("MAX_TRANSFERS = 17", f"MAX_TRANSFERS = {(max_bytes + 15) // 16}", 1),
    ))
    prepare_copy(project_dir / "sim/tools/latency_reference.c", run_dir / "latency_reference.c", (
        ("#define MAX_BYTES 256", f"#define MAX_BYTES {max_bytes}", 1),
    ))


def collect(run_dir):
    pairs = read_pairs(run_dir / "pairs.txt")
    legacy = read_rows(run_dir / "latency_v12.txt", 12)
    aead128 = read_rows(run_dir / "latency_aead128.txt", 10)
    if tuple(pairs) != PAIRS or len(legacy) != len(pairs) or len(aead128) != len(pairs):
        raise ValueError("os testbenches não mediram todos os pares esperados")
    check_outputs(run_dir / "latency_aead128_actual.txt",
                  run_dir / "latency_aead128_expected.txt", len(pairs))
    rows = []
    for index, ((ad, pt), v12, modern) in enumerate(zip(pairs, legacy, aead128)):
        case, count, ad_bytes, pt_bytes, ad_blocks, pt_blocks, total, *phases, passed = v12
        if (case, count, ad_bytes, pt_bytes, ad_blocks, pt_blocks, passed) != (
            index, index + 1, ad, pt, ad // 8 + 1, pt // 8 + 1, 1,
        ):
            raise ValueError(f"caso {index}: medição v1.2 inválida")
        if total != sum(phases) or total != v12_eager_model(ad_blocks, pt_blocks):
            raise ValueError(f"caso {index}: contagem de ciclos v1.2 diverge do modelo")
        if tuple(modern[:3]) != (index, ad, pt):
            raise ValueError(f"caso {index}: medição AEAD128 inválida")
        modern_total = modern[5]
        if modern_total != sum(modern[6:]) or (modern_total, modern[7], modern[8]) != aead128_model(ad, pt):
            raise ValueError(f"caso {index}: contagem de ciclos AEAD128 diverge do modelo")
        rows.append({
            "ad_bytes": ad,
            "pt_bytes": pt,
            "v12_cycles": total,
            "aead128_cycles": modern_total,
            "v12_pt_mbps_at_10mhz": f"{80 * pt / total:.4f}",
            "aead128_pt_mbps_at_10mhz": f"{80 * pt / modern_total:.4f}",
            "aead128_pt_throughput_gain_pct": f"{100 * (total / modern_total - 1):.2f}",
        })
    output = run_dir / "latency_long.csv"
    with output.open("w", encoding="ascii", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    print(f"[LAT_LONG] PASS: {len(rows)} pares validados em ambos os núcleos")
    print(output.read_text(encoding="ascii"), end="")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="action", required=True)
    prepare_parser = subparsers.add_parser("prepare")
    prepare_parser.add_argument("project_dir", type=Path)
    prepare_parser.add_argument("run_dir", type=Path)
    collect_parser = subparsers.add_parser("collect")
    collect_parser.add_argument("run_dir", type=Path)
    args = parser.parse_args()
    if args.action == "prepare":
        prepare(args.project_dir, args.run_dir)
    else:
        collect(args.run_dir)
