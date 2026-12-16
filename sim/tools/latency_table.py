#!/usr/bin/env python3
"""Pares de comprimentos e tabela de latência/vazão dos núcleos v1.2 e AEAD128.

Subcomandos:
  pairs <test_vectors.sv> <saida>   extrai (AD, PT) não preenchidos dos 800 vetores
  grid <max> <saida>                gera todos os pares 0..max para o AEAD128
  table <dir_execucao>              junta as medições em latency.csv e latency_grid.csv
"""
import csv
import re
import statistics
import sys
from pathlib import Path

VECTOR_COUNT = 800
GRID_MAX = 64
V12_FIELDS = ("total", "init", "ad", "pt", "fin")


def unpadded_length(data):
    """Comprimento antes do padding v1.2 (0x80 seguido de zeros até o fim do bloco)."""
    for index in range(len(data) - 1, -1, -1):
        if data[index] == 0x80 and not any(data[index + 1:]):
            return index
        if data[index] != 0:
            break
    raise ValueError("padding v1.2 ausente")


def parse_vectors(path):
    text = path.read_text(encoding="ascii")
    fields = {}
    for match in re.finditer(r"test_vectors\[(\d+)\]\.(pt|ad) = '\{([^}]*)\}", text):
        values = [int(item.split("'h")[1], 16) for item in match.group(3).split(",") if item.strip()]
        fields.setdefault(int(match.group(1)), {})[match.group(2)] = values
    if sorted(fields) != list(range(VECTOR_COUNT)):
        raise ValueError(f"esperados {VECTOR_COUNT} vetores, lidos {len(fields)}")
    pairs = []
    for index in range(VECTOR_COUNT):
        ad, pt = fields[index]["ad"], fields[index]["pt"]
        if len(ad) % 8 or len(pt) % 8:
            raise ValueError(f"vetor {index} não está em blocos de 64 bits")
        pairs.append((unpadded_length(ad), unpadded_length(pt)))
    if len(set(pairs)) != VECTOR_COUNT:
        raise ValueError("pares (AD, PT) repetidos nos vetores")
    return pairs


def write_pairs(path, pairs):
    lines = [str(len(pairs))] + [f"{index} {ad} {pt}" for index, (ad, pt) in enumerate(pairs)]
    path.write_text("\n".join(lines) + "\n", encoding="ascii")


def read_rows(path, width):
    rows = []
    for line in path.read_text(encoding="ascii").splitlines():
        if line.startswith("#") or not line.strip():
            continue
        values = [int(item) for item in line.split()]
        if len(values) != width:
            raise ValueError(f"linha malformada em {path.name}: {line}")
        rows.append(values)
    return rows


def read_pairs(path):
    lines = path.read_text(encoding="ascii").split("\n")
    count = int(lines[0])
    pairs = [tuple(int(v) for v in line.split()[1:]) for line in lines[1:count + 1]]
    if len(pairs) != count:
        raise ValueError(f"{path.name}: contagem incorreta")
    return pairs


def check_outputs(actual_path, expected_path, count):
    """Confere ciphertext||tag emitidos pelo RTL contra a referência C."""
    actual = actual_path.read_text(encoding="ascii").splitlines()
    expected = expected_path.read_text(encoding="ascii").splitlines()
    if len(actual) != count or len(expected) != count:
        raise ValueError(f"{actual_path.name}: {len(actual)} registros; esperado {count}")
    for index, (received, reference) in enumerate(zip(actual, expected)):
        # Formato: "id ad_bytes len hex(ct||tag)"; a tag sempre está presente.
        fields = received.split()
        ref_fields = reference.split()
        if (len(fields) != 4 or fields != ref_fields or int(fields[0]) != index or
                fields[3] != ref_fields[3] or len(fields[3]) != 2 * int(fields[2])):
            raise ValueError(f"{actual_path.name}: caso {index} difere da referência C")


def aead128_model(ad, pt):
    """Ciclos esperados pelo contrato documentado (sem pausas, 1 ciclo de aceitação)."""
    # AD: bloco cheio sem last 12+1; último parcial 13+1; último cheio 25+1
    # (padding extra); AD vazio 1+1. PT: cheio sem last 12+1; último parcial
    # 1+1; último cheio 13+1; vazio 1+1. Init 15; finalização 1+17.
    if ad == 0:
        ad_cycles = 2
    else:
        full, rem = divmod(ad, 16)
        if rem:
            ad_cycles = 13 * full + 14
        else:
            ad_cycles = 13 * (full - 1) + 26
    if pt == 0:
        pt_cycles = 2
    else:
        full, rem = divmod(pt, 16)
        pt_cycles = 13 * full + 2 if rem else 13 * (full - 1) + 14
    return 15 + ad_cycles + pt_cycles + 18, ad_cycles, pt_cycles


def v12_model(ad_blocks, pt_blocks):
    """Ciclos esperados do legado pela FSM: init 13, 8 por bloco, finalização 14."""
    return 13 + 8 * ad_blocks + 8 * (pt_blocks - 1) + 14


def v12_eager_model(ad_blocks, pt_blocks):
    """Legado com AD antecipado: blocos de AD após o primeiro seguem end_da -> conf_da."""
    return v12_model(ad_blocks, pt_blocks) - (ad_blocks - 1)


def rate(bits, cycles):
    return f"{bits / cycles:.4f}"


def describe(label, values):
    return (f"{label}: min={min(values)} media={statistics.mean(values):.2f} "
            f"max={max(values)}")


def table(run_dir):
    pairs = read_pairs(run_dir / "pairs_common.txt")
    v12 = read_rows(run_dir / "latency_v12.txt", 12)
    v12e = read_rows(run_dir / "latency_v12_eager.txt", 12)
    a128 = read_rows(run_dir / "latency_aead128.txt", 10)
    grid = read_rows(run_dir / "latency_grid.txt", 10)
    if len(v12) != VECTOR_COUNT or len(v12e) != VECTOR_COUNT or len(a128) != VECTOR_COUNT:
        raise ValueError("número de medições comuns incorreto")
    check_outputs(run_dir / "latency_aead128_actual.txt",
                  run_dir / "latency_aead128_expected.txt", VECTOR_COUNT)
    check_outputs(run_dir / "latency_grid_actual.txt",
                  run_dir / "latency_grid_expected.txt", len(grid))

    model_errors = 0
    rows = []
    for index, (pair, legacy, eager, modern) in enumerate(zip(pairs, v12, v12e, a128)):
        vector, _count, ad, pt, ad_blocks, pt_blocks, *legacy_cycles, passed = legacy
        vector_e, _count_e, ad_e, pt_e, ad_blocks_e, pt_blocks_e, *eager_cycles, passed_e = eager
        if ((vector_e, ad_e, pt_e, ad_blocks_e, pt_blocks_e) !=
                (vector, ad, pt, ad_blocks, pt_blocks) or passed_e != 1):
            raise ValueError(f"caso {index}: medição antecipada inconsistente")
        case, ad2, pt2, ad_transfers, pt_transfers, *modern_cycles = modern
        if (vector != index or case != index or (ad, pt) != pair or (ad2, pt2) != pair or
                passed != 1):
            raise ValueError(f"caso {index}: pares ou resultado inconsistentes")
        for cycles in (legacy_cycles, eager_cycles, modern_cycles):
            if sum(cycles[1:]) != cycles[0]:
                raise ValueError(f"caso {index}: fases não somam o total")
        if legacy_cycles[0] != v12_model(ad_blocks, pt_blocks):
            model_errors += 1
        if eager_cycles[0] != v12_eager_model(ad_blocks, pt_blocks):
            model_errors += 1
        if tuple(modern_cycles[i] for i in (0, 2, 3)) != aead128_model(ad, pt):
            model_errors += 1
        rows.append({
            "ad_bytes": ad, "pt_bytes": pt,
            "v12_ad_blocks": ad_blocks, "v12_pt_blocks": pt_blocks,
            **{f"v12_{name}": value for name, value in zip(V12_FIELDS, legacy_cycles)},
            **{f"v12e_{name}": value for name, value in zip(V12_FIELDS, eager_cycles)},
            "aead128_ad_transfers": ad_transfers, "aead128_pt_transfers": pt_transfers,
            **{f"aead128_{name}": value for name, value in zip(V12_FIELDS, modern_cycles)},
            "v12_pt_bits_per_cycle": rate(8 * pt, legacy_cycles[0]),
            "v12e_pt_bits_per_cycle": rate(8 * pt, eager_cycles[0]),
            "v12e_ptad_bits_per_cycle": rate(8 * (pt + ad), eager_cycles[0]),
            "v12_ptad_bits_per_cycle": rate(8 * (pt + ad), legacy_cycles[0]),
            "aead128_pt_bits_per_cycle": rate(8 * pt, modern_cycles[0]),
            "aead128_ptad_bits_per_cycle": rate(8 * (pt + ad), modern_cycles[0]),
            "v12_over_aead128": f"{legacy_cycles[0] / modern_cycles[0]:.4f}",
            "v12e_over_aead128": f"{eager_cycles[0] / modern_cycles[0]:.4f}",
        })

    grid_rows = []
    expected_grid = [(ad, pt) for ad in range(GRID_MAX + 1) for pt in range(GRID_MAX + 1)]
    if [(row[1], row[2]) for row in grid] != expected_grid:
        raise ValueError("grade AEAD128 incompleta ou fora de ordem")
    for row in grid:
        case, ad, pt, ad_transfers, pt_transfers, *cycles = row
        if sum(cycles[1:]) != cycles[0]:
            raise ValueError(f"grade {case}: fases não somam o total")
        if tuple(cycles[i] for i in (0, 2, 3)) != aead128_model(ad, pt):
            model_errors += 1
        grid_rows.append({
            "ad_bytes": ad, "pt_bytes": pt,
            "aead128_ad_transfers": ad_transfers, "aead128_pt_transfers": pt_transfers,
            **{f"aead128_{name}": value for name, value in zip(V12_FIELDS, cycles)},
            "aead128_pt_bits_per_cycle": rate(8 * pt, cycles[0]),
            "aead128_ptad_bits_per_cycle": rate(8 * (pt + ad), cycles[0]),
        })

    for name, data in (("latency.csv", rows), ("latency_grid.csv", grid_rows)):
        with (run_dir / name).open("w", newline="", encoding="ascii") as handle:
            writer = csv.DictWriter(handle, fieldnames=list(data[0]))
            writer.writeheader()
            writer.writerows(data)

    print(f"[LAT] CASES: {len(rows)}")
    print(f"[LAT] GRID_CASES: {len(grid_rows)}")
    print(f"[LAT] MODEL_MISMATCHES: {model_errors}")
    for core in ("v12", "v12e", "aead128"):
        for name in V12_FIELDS:
            print(f"[LAT] {describe(f'{core}_{name}', [row[f'{core}_{name}'] for row in rows])}")
    for core in ("v12", "v12e", "aead128"):
        for kind in ("pt", "ptad"):
            key = f"{core}_{kind}_bits_per_cycle"
            best = max(rows, key=lambda row: float(row[key]))
            print(f"[LAT] {key}: max={best[key]} em AD={best['ad_bytes']} PT={best['pt_bytes']}")
    ratios = [float(row["v12_over_aead128"]) for row in rows]
    print(f"[LAT] {describe('v12_over_aead128', ratios)}")
    faster = sum(row["aead128_total"] < row["v12_total"] for row in rows)
    print(f"[LAT] AEAD128_FASTER: {faster}")
    ratios_e = [float(row["v12e_over_aead128"]) for row in rows]
    print(f"[LAT] {describe('v12e_over_aead128', ratios_e)}")
    for label, test in (("FASTER", lambda a, b: a < b), ("TIES", lambda a, b: a == b),
                        ("SLOWER", lambda a, b: a > b)):
        count = sum(test(row["aead128_total"], row["v12e_total"]) for row in rows)
        print(f"[LAT] AEAD128_{label}_VS_V12E: {count}")
    for kind in ("pt", "ptad"):
        bits = sum(8 * (row["pt_bytes"] + (row["ad_bytes"] if kind == "ptad" else 0))
                   for row in rows)
        for core in ("v12", "v12e", "aead128"):
            cycles = sum(row[f"{core}_total"] for row in rows)
            print(f"[LAT] MEAN_RATE_{kind.upper()}_{core.upper()}: {bits / cycles:.4f}")
    for ad, pt in ((1, 8), (8, 8), (16, 16), (15, 17), (1, 32), (32, 16), (32, 32)):
        match = [row for row in rows if (row["ad_bytes"], row["pt_bytes"]) == (ad, pt)]
        for row in match:
            print(f"[LAT] EXEMPLO AD={ad} PT={pt}: v12={row['v12_total']} "
                  f"({row['v12_init']}/{row['v12_ad']}/{row['v12_pt']}/{row['v12_fin']}) "
                  f"v12e={row['v12e_total']} ({row['v12e_ad']}) "
                  f"aead128={row['aead128_total']} ({row['aead128_init']}/"
                  f"{row['aead128_ad']}/{row['aead128_pt']}/{row['aead128_fin']})")
    if model_errors:
        return 1
    print("[LAT] PASS")
    return 0


def main(argv):
    if len(argv) == 4 and argv[1] == "pairs":
        write_pairs(Path(argv[3]), parse_vectors(Path(argv[2])))
        return 0
    if len(argv) == 4 and argv[1] == "grid":
        limit = int(argv[2])
        write_pairs(Path(argv[3]), [(ad, pt) for ad in range(limit + 1) for pt in range(limit + 1)])
        return 0
    if len(argv) == 3 and argv[1] == "table":
        return table(Path(argv[2]))
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
