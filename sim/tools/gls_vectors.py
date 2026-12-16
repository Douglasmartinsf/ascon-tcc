#!/usr/bin/env python3
"""Extrai os 800 vetores v1.2 sem padding para a carga GLS do AEAD128.

Lê sim/test_vectors.sv e grava, por vetor, chave, nonce, AD e PT em bytes na
ordem de transmissão. O padding Ascon (0x80 seguido de zeros) é removido com
a mesma regra de padding_bits em sim/tb/ascon_tb.sv. Formato de saída:

    800
    <count> <alen> <plen> <key hex> <nonce hex> <ad hex ou -> <pt hex ou ->
"""
import re
import sys
from pathlib import Path

VECTOR_COUNT = 800
FIELD = re.compile(
    r"test_vectors\[(\d+)\]\.(count|key|nonce|pt|ad)\s*=\s*([^;]*);")


def unpad(data, index, name):
    for position, value in enumerate(data):
        if value == 0x80 and not any(data[position + 1:]):
            return data[:position]
    raise ValueError(f"Vector {index}: {name} without Ascon padding")


def parse(path):
    vectors = {}
    for match in FIELD.finditer(path.read_text(encoding="ascii")):
        index, name, value = int(match.group(1)), match.group(2), match.group(3).strip()
        entry = vectors.setdefault(index, {})
        if name == "count":
            entry[name] = int(value)
        elif name in ("key", "nonce"):
            literal = value.split("'h", 1)[1]
            if len(literal) != 32:
                raise ValueError(f"Vector {index}: malformed {name}")
            entry[name] = bytes.fromhex(literal)
        else:
            items = value.strip("'{} \n").split(",")
            entry[name] = bytes(int(item.split("'h", 1)[1], 16) for item in items)
    if sorted(vectors) != list(range(VECTOR_COUNT)):
        raise ValueError(f"Expected {VECTOR_COUNT} vectors")
    return vectors


def main():
    vectors = parse(Path(sys.argv[1]))
    lines = [str(VECTOR_COUNT)]
    for index in range(VECTOR_COUNT):
        entry = vectors[index]
        ad = unpad(entry["ad"], index, "AD")
        pt = unpad(entry["pt"], index, "PT")
        lines.append(" ".join([
            str(entry["count"]), str(len(ad)), str(len(pt)),
            entry["key"].hex(), entry["nonce"].hex(),
            ad.hex() or "-", pt.hex() or "-"]))
    Path(sys.argv[2]).write_text("\n".join(lines) + "\n", encoding="ascii")
    print(f"[GLS_VECTORS] VECTORS: {VECTOR_COUNT}")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, IndexError, KeyError) as error:
        sys.exit(f"[GLS_VECTORS] FAIL: {error}")
