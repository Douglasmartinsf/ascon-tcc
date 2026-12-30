#!/usr/bin/env python3
"""Reescreve arcos IOPATH qualificados por borda como arcos COND.

O write_sdf do Design Compiler descreve arcos não unários (XOR, XNOR, MUX,
somadores) com "(IOPATH (posedge A) Y ...)" e "(IOPATH (negedge A) Y ...)".
Os modelos specify da SAED32 não têm caminhos sensíveis a borda para essas
células: usam "if (estado) (A +=> Y)" ou "(A -=> Y)". O VCS aplica então os
dois IOPATH ao mesmo caminho e o último (negedge) prevalece para ambas as
bordas, sem aviso. Como o estado das outras entradas determina a polaridade,
a conversão é exata:
  +=>  subida de Y vem de posedge, descida de negedge;
  -=>  subida de Y vem de negedge, descida de posedge.

Uso: sdf_cond.py celulas.v entrada.sdf saida.sdf
"""
import re
import sys

MODULE = re.compile(r"^module\s+(\w+)\s*\(.*?^endmodule", re.M | re.S)
PATH = re.compile(r"if\s*\(([^;]*?)\)\s*\(\s*(\w+)\s*([+-])=>\s*(\w+)\s*\)\s*=", re.S)
EDGE = re.compile(r"^(\s*)\(\s*IOPATH\s*\(\s*(posedge|negedge)\s+(\w+)\s*\)\s*(\w+)\s*"
                  r"(\([^()]*\))\s*(\([^()]*\))\s*\)\s*$")
EDGE_PORT = re.compile(r"\(\s*(posedge|negedge)\b")
SEQUENTIAL = re.compile(r"S?DFF|(C?LATCH|LAR|LAS|LNAN|CG|AODFF|RDFF|RSDFF)")


def main():
    cells, source, target = sys.argv[1:4]
    models = {}
    for module in MODULE.finditer(open(cells).read()):
        for cond, pin, sign, out in PATH.findall(module[0]):
            models.setdefault((module[1], pin, out), []).append((" ".join(cond.split()), sign))

    cell, pending, converted = None, {}, 0
    with open(source) as sdf, open(target, "w") as result:
        for number, line in enumerate(sdf, 1):
            found = re.search(r'\(CELLTYPE "(\w+)"\)', line)
            if found:
                cell = found[1]
            arc = EDGE.match(line)
            # Os flip-flops têm caminhos sensíveis a borda no próprio modelo.
            if not arc or (cell, arc[3], arc[4]) not in models:
                # Borda em outro formato também é recusada, para não passar sem conversão.
                if EDGE_PORT.search(line) and not SEQUENTIAL.match(cell or ""):
                    sys.exit(f"{source}:{number}: arco com borda sem modelo condicional em {cell}")
                if pending:
                    sys.exit(f"{source}:{number}: par de bordas incompleto em {cell}")
                result.write(line)
                continue
            indent, edge, pin, out, rise, fall = arc.groups()
            if edge == "posedge":
                if pending:
                    sys.exit(f"{source}:{number}: par de bordas incompleto em {cell}")
                pending = {"key": (pin, out), "rise": rise, "fall": fall}
                continue
            if pending.get("key") != (pin, out):
                sys.exit(f"{source}:{number}: negedge sem posedge em {cell}")
            for cond, sign in models[cell, pin, out]:
                values = (pending["rise"], fall) if sign == "+" else (rise, pending["fall"])
                result.write(f"{indent}(COND {cond} (IOPATH {pin} {out} {values[0]} {values[1]}))\n")
            pending, converted = {}, converted + 1
    print(f"[SDF_COND] ARCS: {converted}")


main()
