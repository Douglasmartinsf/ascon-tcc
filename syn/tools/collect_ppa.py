#!/usr/bin/env python3
"""Consolida área, temporização, latência, vazão, potência e energia dos dois topos.

Lê somente relatórios já gerados pelas execuções aprovadas e escreve, de forma
determinística (sem datas nem caminhos absolutos na saída):

  <saída>/ppa.csv               uma linha por topo e cenário (dc_100ns, dc_20ns, fmax);
                                 colunas com a unidade no nome, ponto decimal
  <saída>/ppa_blocos.csv        área por bloco funcional a 100 ns (formato longo)
  <saída>/ppa_fontes.tsv        arquivos lidos e seus sha256
  <saída>/tabelas/*.tex         tabelas LaTeX (booktabs, vírgula decimal) para o Overleaf
  <saída>/tabelas/*.dat         dados pgfplots (ponto decimal, separados por espaço)

Os IDs das execuções entram por argumento (TOPO=ID para as execuções por topo);
diretórios são resolvidos relativos à raiz do repositório: syn/log/<ID> para DC,
fmax, Formality e potência; sim/work/<ID> para GLS e latência.

Fórmulas (repetidas nas notas das tabelas):
  GE                     = área de células / área da NAND2X1_HVT (2,54144 µm²)
  área combinacional     = área de células - área sequencial
  fmax [MHz]             = 1000 / menor período medido com WNS >= 0 [ns]
  vazão em regime        = bits por bloco / ciclos por bloco
                           (v1.2: 64 b / 8 ciclos; AEAD128: 128 b / 13 ciclos)
  vazão média no conjunto= soma dos bits / soma dos ciclos totais das 800 operações
  vazão [Mbit/s]         = vazão [bit/ciclo] x f [MHz]
  eficiência             = vazão [Mbit/s] / área [kGE] (área do mesmo cenário)
  E_op  [pJ]             = P [µW] x janela da GLS [ns] / operações x 1e-3
  E_bit [pJ/bit]         = P [µW] x janela da GLS [ns] / bits x 1e-3
  (janela = soma das janelas ativas das operações, da aceitação do init até
   end_tag_o; é a DURATION do SAIF que gerou P)

Antes de gravar qualquer saída, o coletor valida as execuções e aborta se
alguma não for aprovada ou não corresponder ao cenário: marcador PASS e
período esperado de cada síntese, setup atendido, mesma biblioteca (SHA-256)
em todas as ferramentas, Formality sem pontos falhos/não verificados/
abortados, GLS sem falhas nem violações de temporização, e potência calculada
com o mesmo SAIF (hash, instância, duração e período) que a GLS registrou.
"""

import argparse
import csv
import hashlib
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOPS = ("ascon", "ascon_aead128")
NAME = {"ascon": "Ascon-128 v1.2", "ascon_aead128": "Ascon-AEAD128"}
SHORT = {"ascon": "v1.2", "ascon_aead128": "AEAD128"}
PREFIX = {"ascon": "v12", "ascon_aead128": "aead128"}  # colunas de latency.csv
GE_CELL = "NAND2X1_HVT"
GE_UM2 = 2.54144  # área da NAND2X1_HVT na saed32hvt_ss0p75v125c
LIBRARY = "SAED32 HVT saed32hvt\\_ss0p75v125c (ss, 0,75 V, 125\\,$^\\circ$C)"
# Vazão em regime permanente: (bits absorvidos por bloco, ciclos por bloco).
# v1.2: bloco de 64 bits com p^6 (8 ciclos por bloco no contrato legado);
# AEAD128: bloco de 128 bits com p^8 (13 ciclos por bloco, integracao-topo-aead128.md).
STEADY = {"ascon": (64, 8), "ascon_aead128": (128, 13)}
MIN_SAIF_ANNOTATION_PCT = 95.0  # cobertura mínima de nets anotadas pelo SAIF
MAX_WINDOW_DELTA_CYCLES = 2.0  # |ciclos/op da janela GLS - média RTL| aceito
PHASES = (("init", "Inicialização"), ("ad", "Dados associados"),
          ("pt", "Texto claro"), ("fin", "Finalização"), ("total", "Total"))
UM2 = "$\\mu$m$^2$"
FONTE = ("% \\fonte{Elaborado pelo autor.}  % descomente se a classe (mdt-ufsm/abnTeX2) "
         "definir \\fonte; não foi possível confirmar")

# Blocos funcionais por topo: (chave, rótulo LaTeX, [(instância, modo)]).
# modo "arvore" soma a instância e todas as descendentes (= Absolute Total);
# modo "local" soma só as colunas locais (combinacional + não combinacional).
DETAIL = {
    "ascon": [
        ("controle", "Controle: FSM (\\texttt{U0})", [("U0", "arvore")]),
        ("contador", "Contador de rodadas (\\texttt{U2})", [("U2", "arvore")]),
        ("pc", "Rodada: $p_C$ (\\texttt{Pc})", [("U3/Pc_instance", "arvore")]),
        ("ps", "Rodada: $p_S$ (\\texttt{Ps})", [("U3/Ps_instance", "arvore")]),
        ("pl", "Rodada: $p_L$ (\\texttt{Pl})", [("U3/Pl_instance", "arvore")]),
        ("estado", "Registrador de estado (320\\,b)",
         [("U3/state_register_instance", "arvore")]),
        ("mux", "Multiplexador de estado", [("U3/mux_instance", "arvore")]),
        ("xor_begin", "XOR na entrada da permutação", [("U3/xor_begin", "arvore")]),
        ("xor_end", "XOR na saída da permutação", [("U3/xor_end", "arvore")]),
        ("ucipher", "Registrador de texto cifrado (64\\,b)", [("U3/UCipher", "arvore")]),
        ("utag", "Registrador de tag (128\\,b)", [("U3/UTag", "arvore")]),
        ("topo", "Lógica local do topo", [("ascon", "local"), ("U3", "local")]),
    ],
    "ascon_aead128": [
        ("topo", "Topo: configuração e truncamento da tag",
         [("ascon_aead128", "local")]),
        ("controlador", "Controlador: FSM e registradores de dado, chave, "
         "texto cifrado e tag", [("controller", "local")]),
        ("dp_local", "\\textit{Datapath}: estado (320\\,b), absorção e seleção",
         [("controller/datapath", "local")]),
        ("dp_perm", "\\textit{Datapath}/permutação: registrador e lógica local",
         [("controller/datapath/permutation", "local")]),
        ("dp_counter", "\\textit{Datapath}/permutação: contador de rodadas",
         [("controller/datapath/permutation/counter", "arvore")]),
        ("dp_pc", "\\textit{Datapath}/permutação: $p_C$",
         [("controller/datapath/permutation/pc", "arvore")]),
        ("dp_ps", "\\textit{Datapath}/permutação: $p_S$",
         [("controller/datapath/permutation/ps", "arvore")]),
        ("dp_pl", "\\textit{Datapath}/permutação: $p_L$",
         [("controller/datapath/permutation/pl", "arvore")]),
        ("init_local", "Inicialização: estado (320\\,b) e chave (128\\,b)",
         [("controller/initialization", "local")]),
        ("init_perm", "Inicialização/permutação: registrador e lógica local",
         [("controller/initialization/permutation", "local")]),
        ("init_counter", "Inicialização/permutação: contador de rodadas",
         [("controller/initialization/permutation/counter", "arvore")]),
        ("init_pc", "Inicialização/permutação: $p_C$",
         [("controller/initialization/permutation/pc", "arvore")]),
        ("init_ps", "Inicialização/permutação: $p_S$",
         [("controller/initialization/permutation/ps", "arvore")]),
        ("init_pl", "Inicialização/permutação: $p_L$",
         [("controller/initialization/permutation/pl", "arvore")]),
    ],
}

# Agrupamento comparável entre os topos (chaves de DETAIL).
GROUPS = [
    ("rodada", "Rodada da permutação ($p_C+p_S+p_L$)",
     {"ascon": ["pc", "ps", "pl"],
      "ascon_aead128": ["dp_pc", "dp_ps", "dp_pl", "init_pc", "init_ps", "init_pl"]}),
    ("estado_perm", "Registrador de estado da permutação e lógica local",
     {"ascon": ["estado"], "ascon_aead128": ["dp_perm", "init_perm"]}),
    ("contador", "Contador de rodadas",
     {"ascon": ["contador"], "ascon_aead128": ["dp_counter", "init_counter"]}),
    ("controle", "Controle (FSM; no AEAD128, com registradores de E/S)",
     {"ascon": ["controle"], "ascon_aead128": ["controlador"]}),
    ("absorcao", "Absorção, seleção e registradores do caminho de dados",
     {"ascon": ["mux", "xor_begin", "xor_end", "ucipher", "utag"],
      "ascon_aead128": ["dp_local"]}),
    ("inicializacao", "Bloco de inicialização dedicado (estado e chave)",
     {"ascon": [], "ascon_aead128": ["init_local"]}),
    ("topo", "Lógica local do topo",
     {"ascon": ["topo"], "ascon_aead128": ["topo"]}),
]

SOURCES = []  # (caminho relativo, sha256) de cada arquivo lido


# ----------------------------------------------------------------------------
# Leitura
# ----------------------------------------------------------------------------
def die(message):
    sys.exit(f"[PPA] ERRO: {message}")


def read_text(path):
    path = Path(path)
    if not path.is_file():
        die(f"arquivo ausente: {rel(path)}")
    data = path.read_bytes()
    SOURCES.append((rel(path), hashlib.sha256(data).hexdigest()))
    return data.decode("utf-8", errors="replace")


def file_sha256(path):
    """SHA-256 de um arquivo binário ou grande, registrado como fonte."""
    path = Path(path)
    if not path.is_file():
        die(f"arquivo ausente: {rel(path)}")
    digest = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    SOURCES.append((rel(path), digest.hexdigest()))
    return digest.hexdigest()


def dc_artifacts(run_id, top):
    """Artefatos de uma execução de syn/run_dc.sh (como em syn/lib/dc_run.sh)."""
    return {"netlist": ROOT / "syn/netlist" / run_id / f"{top}_mapped.v",
            "sdf": ROOT / "syn/netlist" / run_id / f"{top}_mapped.sdf",
            "ddc": ROOT / "syn/mapped" / run_id / f"{top}.ddc",
            "svf": ROOT / "syn/mapped" / run_id / f"{top}.svf"}


def rel(path):
    try:
        return str(Path(path).resolve().relative_to(ROOT))
    except ValueError:
        return str(path)


def run_dir(base, run_id):
    path = ROOT / base / run_id
    if not path.is_dir():
        die(f"diretório de execução inexistente: {base}/{run_id}")
    return path


def read_kv(path):
    """status.tsv de duas colunas (chave, valor)."""
    out = {}
    for line in read_text(path).splitlines():
        if "\t" in line:
            key, value = line.split("\t", 1)
            out[key.strip()] = value.strip()
    return out


def read_table(path, delimiter="\t"):
    return list(csv.DictReader(read_text(path).splitlines(), delimiter=delimiter))


def parse_area(path):
    """Resumo e seção 'Hierarchical area distribution' de report_area -hierarchy."""
    text = read_text(path)
    summary = {}
    for key, label in (("comb_area", "Combinational area"),
                       ("bufinv_area", "Buf/Inv area"),
                       ("seq_area", "Noncombinational area"),
                       ("net_area", "Net Interconnect area"),
                       ("cell_area", "Total cell area"),
                       ("total_area", "Total area"),
                       ("comb_cells", "Number of combinational cells"),
                       ("seq_cells", "Number of sequential cells"),
                       ("bufinv_cells", "Number of buf/inv")):
        match = re.search(rf"^{re.escape(label)}:\s+([0-9.]+)", text, re.M)
        if not match:
            die(f"{rel(path)}: campo '{label}' ausente")
        summary[key] = float(match.group(1))
    section = text.split("Hierarchical area distribution", 1)
    if len(section) != 2:
        die(f"{rel(path)}: seção hierárquica ausente")
    hier = {}
    dashes = 0
    for line in section[1].splitlines():
        if line.startswith("-----"):
            dashes += 1
            if dashes == 3:
                break
            continue
        if dashes != 2:
            continue
        tok = line.split()
        if len(tok) != 7:
            die(f"{rel(path)}: linha inesperada: {line!r}")
        hier[tok[0]] = {"abs": float(tok[1]), "comb": float(tok[3]),
                        "seq": float(tok[4]), "design": tok[6]}
    if not hier:
        die(f"{rel(path)}: hierarquia vazia")
    return summary, hier


def parse_reference_ff(path, top):
    """Flip-flops locais por desenho (células folha com atributo 'n')."""
    design = top
    ff = {}
    for line in read_text(path).splitlines():
        match = re.match(r"^Design:\s+(\S+)", line)
        if match:
            design = match.group(1)
            continue
        tok = line.split()
        if len(tok) < 4 or tok[0] in ("Reference", "Total"):
            continue
        try:
            float(tok[1])
            nums = tok[1:4]
            attrs = " ".join(tok[4:])
        except ValueError:
            nums = tok[2:5]
            attrs = " ".join(tok[5:])
        try:
            count = int(float(nums[1]))
            float(nums[0]), float(nums[2])
        except (ValueError, IndexError):
            continue
        flags = {a.strip() for a in attrs.split(",") if a.strip()}
        if "n" in flags and "h" not in flags:
            ff[design] = ff.get(design, 0) + count
    return ff


def parse_timing(path):
    """Primeiro (pior) caminho de report_timing -max_paths N."""
    text = read_text(path)
    out = {}
    for key, pattern in (("start", r"Startpoint:\s+(\S+)"),
                         ("end", r"Endpoint:\s+(\S+)"),
                         ("arrival", r"data arrival time\s+([0-9.]+)"),
                         ("slack", r"slack \(([^)]*)\)\s+(-?[0-9.]+)")):
        match = re.search(pattern, text)
        if not match:
            die(f"{rel(path)}: '{key}' ausente")
        out[key] = match.group(1) if key != "slack" else float(match.group(2))
    out["arrival"] = float(out["arrival"])
    return out


def parse_qor(path):
    text = read_text(path)
    out = {}
    for key, label in (("levels", "Levels of Logic"),
                       ("cp_length", "Critical Path Length")):
        match = re.search(rf"{label}:\s+([0-9.]+)", text)
        if not match:
            die(f"{rel(path)}: '{label}' ausente")
        out[key] = float(match.group(1))
    return out


POWER_SCALE = {"pW": 1e-6, "nW": 1e-3, "uW": 1.0, "mW": 1e3, "W": 1e6}


def report_power_value(text, label, path):
    """Valor em µW de uma linha 'label = valor unidade' do power.rpt."""
    match = re.search(rf"^\s*{label}\s*=\s*([0-9.eE+-]+)\s*(pW|nW|uW|mW|W)\b", text, re.M)
    if not match:
        die(f"{rel(path)}: '{label}' ausente")
    return float(match.group(1)) * POWER_SCALE[match.group(2)]


def same_value(a, b, rel_tol=1e-5, abs_tol=1e-6):
    return abs(a - b) <= max(rel_tol * max(abs(a), abs(b)), abs_tol)


def parse_power(run, top):
    """Potência lida do próprio power.rpt; o status.tsv só é conferido contra ele."""
    status = read_kv(run / "status.tsv")
    rpt = run / "power.rpt"
    text = read_text(rpt)
    design = re.search(r"^Design\s*:\s*(\S+)", text, re.M)
    if not design or design.group(1) != top:
        die(f"{rel(rpt)}: relatório de {design.group(1) if design else '?'}, esperado {top}")
    report = {key: report_power_value(text, label, rpt) for key, label in (
        ("internal_uw", "Cell Internal Power"), ("switching_uw", "Net Switching Power"),
        ("dynamic_uw", "Total Dynamic Power"), ("leakage_uw", "Cell Leakage Power"))}
    groups = {}
    for name in ("clock_network", "register", "combinational"):
        match = re.search(rf"^{name}\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)", text, re.M)
        if not match:
            die(f"{rel(rpt)}: grupo {name} ausente")
        groups[name] = float(match.group(4))  # coluna Total, em µW
    total = re.search(r"^Total\s+\S+\s+\S+\s+\S+\s+\S+\s+\S+\s+\S+\s+([0-9.eE+-]+)\s*"
                      r"(pW|nW|uW|mW|W)\b", text, re.M)
    if not total:
        die(f"{rel(rpt)}: linha Total ausente")
    report_total = float(total.group(1)) * POWER_SCALE[total.group(2)]
    # Coerência interna do relatório (arredondado a 4 casas em µW). O total
    # publicado é dinâmica + fuga, como nas linhas da tabela.
    if not same_value(report["internal_uw"] + report["switching_uw"], report["dynamic_uw"],
                      abs_tol=2e-3) or \
            not same_value(report["dynamic_uw"] + report["leakage_uw"], report_total,
                           abs_tol=2e-3):
        die(f"{rel(rpt)}: interna + chaveamento + fuga não fecham com os totais")
    report["total_uw"] = report["dynamic_uw"] + report["leakage_uw"]
    saif = read_text(run / "saif.rpt")
    match = re.search(r"^\s*Nets\s+(\d+)\s*\(\s*([0-9.]+)%\)\s+\d+\s*\([^)]*\)\s+"
                      r"\d+\s*\([^)]*\)\s+(\d+)", saif, re.M)
    if not match:
        die(f"{rel(run / 'saif.rpt')}: linha Nets ausente")
    conflicts = re.search(r"There are (\d+) switching activity information conflicts", saif)
    report["nets_annotated_pct"] = float(match.group(2))
    report["saif_conflicts"] = int(conflicts.group(1)) if conflicts else 0
    read_text(run / "power_hier.rpt")  # registrada como fonte
    if f"[POWER] PASS: {top}" not in read_text(run / "dc.log").splitlines():
        die(f"{rel(run)}: dc.log sem [POWER] PASS")
    for key in ("top", "dc_run", "gls_run", "saif_sha256", "saif_instance", "library_sha256",
                "ddc_sha256", "clock_period_ns", "saif_conflicts", "nets_annotated_pct",
                "internal_uw", "switching_uw", "dynamic_uw", "leakage_uw"):
        if not status.get(key):
            die(f"{rel(run)}: status.tsv sem {key} (gere com syn/run_power.sh atual)")
    # O status.tsv é derivado do relatório; qualquer divergência indica edição
    # ou relatório trocado, e a coleta é recusada.
    diverge = [k for k in ("internal_uw", "switching_uw", "dynamic_uw", "leakage_uw",
                           "nets_annotated_pct")
               if not same_value(float(status[k]), report[k])]
    if int(status["saif_conflicts"]) != report["saif_conflicts"]:
        diverge.append("saif_conflicts")
    if diverge:
        die(f"{rel(run)}: status.tsv diverge de power.rpt/saif.rpt em {', '.join(diverge)}")
    out = dict(report)
    out["clock_period_ns"] = float(status["clock_period_ns"])
    for key in ("top", "dc_run", "gls_run", "saif_sha256", "saif_instance",
                "library_sha256", "ddc_sha256"):
        out[key] = status[key]
    out["groups"] = groups
    out["nets_annotated"] = int(match.group(1))
    out["nets_total"] = int(match.group(3))
    return out


def parse_gls(run, top):
    """gls.tsv do topo e linhas '[GLS] CHAVE: valor' e '[TB] ...' dos logs."""
    meta = read_kv(run / top / "gls.tsv")
    for key in ("dc_run", "saif_sha256", "saif_instance", "clock_period_ns",
                "window_ns", "saif_duration_ns", "operations", "timing_violations",
                "netlist_sha256", "sdf_sha256"):
        if not meta.get(key):
            die(f"GLS {top}: gls.tsv sem {key} (gere com sim/run_gls_vcs.sh atual)")
    saif = run / top / meta["saif"]
    if hashlib.sha256(saif.read_bytes()).hexdigest() != meta["saif_sha256"]:
        die(f"GLS {top}: SAIF difere do hash registrado em gls.tsv")
    files = sorted((run / top).glob("*.log")) + [run / f"gls_{top}.log"]
    values = {}
    for path in files:
        if not path.is_file():
            continue
        for line in read_text(path).splitlines():
            match = re.match(r"^\[(GLS|TB)\]\s+([A-Z_ ]+?):\s+(\S+)\s*$", line)
            if match:
                values[f"{match.group(1)}_{match.group(2).replace(' ', '_')}"] = \
                    match.group(3)
            elif line.strip() == "[GLS] PASS":
                values["GLS_PASS"] = "1"
    for key in ("GLS_WINDOW_NS", "GLS_OPERATIONS", "GLS_TIMING_VIOLATIONS"):
        if key not in values:
            die(f"GLS {top}: '{key}' ausente nos logs de {rel(run)}")
    out = {"window_ns": float(values["GLS_WINDOW_NS"]),
           "window_cycles": float(values.get("GLS_WINDOW_CYCLES", "nan")),
           "operations": int(values["GLS_OPERATIONS"]),
           "timing_violations": int(values["GLS_TIMING_VIOLATIONS"]),
           "dc_run": meta["dc_run"], "saif_sha256": meta["saif_sha256"],
           "saif_instance": meta["saif_instance"],
           "clock_period_ns": float(meta["clock_period_ns"]),
           "saif_duration_ns": float(meta["saif_duration_ns"]),
           "netlist_sha256": meta["netlist_sha256"], "sdf_sha256": meta["sdf_sha256"]}
    if abs(out["window_ns"] - float(meta["window_ns"])) > 0.01 or \
            abs(out["window_ns"] - out["saif_duration_ns"]) > 0.01:
        die(f"GLS {top}: janela do log, gls.tsv e DURATION do SAIF divergem")
    if out["operations"] != int(meta["operations"]) or \
            out["timing_violations"] != int(meta["timing_violations"]):
        die(f"GLS {top}: gls.tsv diverge do log")
    if "TB_TESTS_PASSED" in values:  # testbench dos 800 vetores v1.2
        out["passed"] = int(values["TB_TESTS_PASSED"])
        out["failed"] = int(values["TB_TESTS_FAILED"])
    elif "GLS_CASES" in values:  # testbench AEAD128 com referência C
        out["failed"] = int(values["GLS_FAILURES"])
        out["passed"] = int(values["GLS_CASES"]) - out["failed"]
        if "GLS_PASS" not in values:
            die(f"GLS {top}: marcador [GLS] PASS ausente")
    else:
        die(f"GLS {top}: contagem de aprovados ausente")
    return out


# ----------------------------------------------------------------------------
# Cálculos
# ----------------------------------------------------------------------------
def subtree_sum(hier, inst, mode, ff_by_design):
    if inst not in hier:
        die(f"instância ausente em area.rpt: {inst}")
    if mode == "local":
        members = [inst]
    else:
        members = [p for p in hier if p == inst or p.startswith(inst + "/")]
        if inst == next(iter(hier)):  # topo em modo árvore: tudo
            members = list(hier)
    comb = sum(hier[p]["comb"] for p in members)
    seq = sum(hier[p]["seq"] for p in members)
    ff = sum(ff_by_design.get(hier[p]["design"], 0) for p in members)
    # Em modo árvore o total é o Absolute Total do relatório (a soma das locais
    # difere dele só por arredondamento, verificado em blocks_for).
    total = hier[inst]["abs"] if mode == "arvore" else comb + seq
    return comb, seq, ff, total


def blocks_for(top, hier, ff_by_design, cell_area, seq_cells):
    rows = {}
    for key, label, members in DETAIL[top]:
        comb = seq = ff = tot = 0.0
        for inst, mode in members:
            c, s, f, t = subtree_sum(hier, inst, mode, ff_by_design)
            comb, seq, ff, tot = comb + c, seq + s, ff + f, tot + t
        rows[key] = {"label": label, "comb": comb, "seq": seq, "total": tot,
                     "ff": int(ff), "instances": "+".join(
                         f"{i}({'local' if m == 'local' else 'total'})" for i, m in members)}
    total = sum(r["total"] for r in rows.values())
    if abs(total - cell_area) > 0.05:
        die(f"{top}: blocos somam {total:.4f} µm², relatório tem {cell_area:.4f} µm²")
    ffs = sum(r["ff"] for r in rows.values())
    if ffs != seq_cells:
        die(f"{top}: blocos somam {ffs} FF, status.tsv tem {seq_cells}")
    for inst, row in hier.items():  # Absolute Total = soma das locais da subárvore
        c, s, _, _ = subtree_sum(hier, inst, "arvore", ff_by_design)
        if abs(c + s - row["abs"]) > 0.05:
            die(f"{top}: Absolute Total incoerente em {inst}")
    return rows


def parse_drc(path):
    """Violações de max_transition/max_capacitance que restam em constraints.rpt."""
    out = {rule: [0, 0.0] for rule in ("max_transition", "max_capacitance")}
    section = None
    for line in read_text(path).splitlines():
        header = re.match(r"^   ([a-z_]+)$", line)
        if header:
            section = header.group(1)
        elif section in out and "(VIOLATED)" in line and "PIN :" not in line:
            slack = float(line.split()[-2])
            count, worst = out[section]
            out[section] = [count + 1, slack if count == 0 else min(worst, slack)]
    return {f"{rule}_{k}": v for rule, (n, w) in out.items()
            for k, v in (("violations", n), ("worst_slack", w))}


def dc_scenario(run_id, top, period_ns=None):
    run = run_dir("syn/log", run_id)
    status = read_kv(run / "status.tsv")
    if status.get("top") != top:
        die(f"{run_id}: topo {status.get('top')} difere de {top}")
    if status.get("tool") != "dc" or status.get("mode") != "mapped":
        die(f"{run_id}: não é uma síntese DC mapeada")
    if f"[DC] PASS: {top}" not in read_text(run / "dc.log").splitlines():
        die(f"{run_id}: dc.log sem [DC] PASS: {top}")
    if not status.get("library_sha256"):
        die(f"{run_id}: status.tsv sem library_sha256")
    artifacts = {}
    for kind, path in dc_artifacts(run_id, top).items():
        recorded = status.get(f"{kind}_sha256")
        if not recorded:
            die(f"{run_id}: status.tsv sem {kind}_sha256 (gere com syn/run_dc.sh atual)")
        if file_sha256(path) != recorded:
            die(f"{run_id}: {kind} difere do SHA-256 registrado na síntese")
        artifacts[kind] = recorded
    period = round(float(status["clock_period_ns"]), 4)
    if period_ns is not None and abs(period - period_ns) > 1e-6:
        die(f"{run_id}: período {period:g} ns, esperado {period_ns:g} ns")
    if float(status["wns_ns"]) < 0:
        die(f"{run_id}: setup violado (WNS {status['wns_ns']} ns)")
    summary, hier = parse_area(run / "area.rpt")
    if abs(summary["cell_area"] - float(status["cell_area"])) > 0.01:
        die(f"{run_id}: area.rpt e status.tsv divergem na área total")
    ff = parse_reference_ff(run / "reference.rpt", top)
    timing = parse_timing(run / "timing.rpt")
    qor = parse_qor(run / "qor.rpt")
    out = {
        "dc_run": run_id,
        "period_ns": round(float(status["clock_period_ns"]), 4),  # DC grava 18.700001
        "wns_ns": float(status["wns_ns"]),
        "whs_ns": float(status["whs_ns"]),
        "cell_area": float(status["cell_area"]),
        "seq_area": float(status["sequential_area"]),
        "leaf_cells": int(status["leaf_cells"]),
        "seq_cells": int(status["sequential_cells"]),
        "bufinv_cells": int(summary["bufinv_cells"]),
        "bufinv_area": summary["bufinv_area"],
        "net_area": summary["net_area"],
        "timing": timing, "qor": qor, "hier": hier, "ff": ff,
        "library_sha256": status["library_sha256"],
        "artifacts": artifacts,
        "drc": parse_drc(run / "constraints.rpt"),
    }
    if abs(timing["slack"] - out["wns_ns"]) > 0.01:
        die(f"{run_id}: slack do timing.rpt difere do WNS do status.tsv")
    out["comb_area"] = out["cell_area"] - out["seq_area"]
    out["comb_cells"] = out["leaf_cells"] - out["seq_cells"]
    out["freq_mhz"] = 1000.0 / out["period_ns"]
    return out


def latency_stats(rows, top, common=False):
    p = "v12e" if common and top == "ascon" else PREFIX[top]
    stats = {}
    for phase, _ in PHASES:
        values = [int(r[f"{p}_{phase}"]) for r in rows]
        stats[phase] = (min(values), sum(values) / len(values), max(values), sum(values))
    pt_bits = sum(8 * int(r["pt_bytes"]) for r in rows)
    ad_bits = sum(8 * int(r["ad_bytes"]) for r in rows)
    total_cycles = stats["total"][3]
    stats["pt_bits"], stats["adpt_bits"] = pt_bits, pt_bits + ad_bits
    stats["mean_pt_bpc"] = pt_bits / total_cycles
    stats["mean_adpt_bpc"] = (pt_bits + ad_bits) / total_cycles
    best_pt = max(rows, key=lambda r: 8 * int(r["pt_bytes"]) / int(r[f"{p}_total"]))
    best_adpt = max(rows, key=lambda r: 8 * (int(r["pt_bytes"]) + int(r["ad_bytes"]))
                    / int(r[f"{p}_total"]))
    stats["max_pt_bpc"] = 8 * int(best_pt["pt_bytes"]) / int(best_pt[f"{p}_total"])
    stats["max_pt_at"] = (int(best_pt["ad_bytes"]), int(best_pt["pt_bytes"]))
    stats["max_adpt_bpc"] = (8 * (int(best_adpt["pt_bytes"]) + int(best_adpt["ad_bytes"]))
                             / int(best_adpt[f"{p}_total"]))
    stats["max_adpt_at"] = (int(best_adpt["ad_bytes"]), int(best_adpt["pt_bytes"]))
    return stats


def check_steady(lat_rows, grid_rows):
    """Confere as constantes de regime com as medições."""
    by_blocks = {}
    for r in lat_rows:
        by_blocks.setdefault(int(r["v12_pt_blocks"]), set()).add(int(r["v12_pt"]))
    ks = sorted(by_blocks)
    for a, b in zip(ks, ks[1:]):
        if len(by_blocks[a]) != 1 or len(by_blocks[b]) != 1:
            die("latency.csv: fase PT do v1.2 não depende só do nº de blocos")
        step = (next(iter(by_blocks[b])) - next(iter(by_blocks[a]))) / (b - a)
        if step != STEADY["ascon"][1]:
            die(f"latency.csv: {step} ciclos/bloco no v1.2 (esperado {STEADY['ascon'][1]})")
    grid = {(int(r["ad_bytes"]), int(r["pt_bytes"])): int(r["aead128_total"])
            for r in grid_rows}
    for pt in (16, 32, 48):
        step = grid[(0, pt + 16)] - grid[(0, pt)]
        if step != STEADY["ascon_aead128"][1]:
            die(f"latency_grid.csv: {step} ciclos/bloco no AEAD128 "
                f"(esperado {STEADY['ascon_aead128'][1]})")


# ----------------------------------------------------------------------------
# Formatação LaTeX
# ----------------------------------------------------------------------------
def num(x, nd=2, sign=False):
    """Número com vírgula decimal e \\, como separador de milhar."""
    if x is None or (isinstance(x, float) and math.isnan(x)):
        return "---"
    s = f"{abs(x):,.{nd}f}".replace(",", "@").replace(".", ",").replace("@", "\\,")
    if x < 0 and float(f"{abs(x):.{nd}f}") != 0:
        return "$-$" + s
    return ("+" + s) if sign else s


def ratio(a, b, nd=2, floor=0.0):
    """a/b; '---' quando um dos termos é nulo ou b está abaixo de floor."""
    return "---" if not a or not b or b < floor else num(a / b, nd) + "$\\times$"


def tt(path):
    return "\\texttt{" + path.replace("_", "\\_").replace("/", "/\\allowbreak{}") + "}"


def table(label, caption, colspec, header, body, notes):
    lines = ["\\begin{table}[htbp]", "  \\centering", "  \\small",
             f"  \\caption{{{caption}}}", f"  \\label{{{label}}}",
             f"  \\begin{{tabular}}{{{colspec}}}", "    \\toprule"]
    lines += ["    " + h for h in header]
    lines.append("    \\midrule")
    for row in body:
        lines.append("    " + (row if isinstance(row, str) else " & ".join(row) + " \\\\"))
    lines += ["    \\bottomrule", "  \\end{tabular}", "  " + FONTE,
              "  \\par\\smallskip",
              "  {\\footnotesize\\raggedright Nota: " + " ".join(notes) + "\\par}",
              "\\end{table}", ""]
    return "\n".join(lines)


# ----------------------------------------------------------------------------
# Principal
# ----------------------------------------------------------------------------
def pairs(values, option):
    out = {}
    for item in values or []:
        if "=" not in item:
            die(f"{option}: use TOPO=ID ({item!r})")
        top, run = item.split("=", 1)
        if top not in TOPS:
            die(f"{option}: topo desconhecido {top!r}")
        out[top] = run
    missing = [t for t in TOPS if t not in out]
    if missing:
        die(f"{option}: faltam execuções para {', '.join(missing)}")
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    for opt, desc in (("--dc-100", "DC no período canônico de 100 ns"),
                      ("--dc-20", "DC a 20 ns (período comum)"),
                      ("--fmax", "busca de fmax (syn/log/<topo>.fmax.<id>)"),
                      ("--fm", "Formality (syn/log/<topo>.fm.<id>)"),
                      ("--power", "potência com SAIF (syn/log/<topo>.power.<id>)")):
        ap.add_argument(opt, action="append", metavar="TOPO=ID", required=True, help=desc)
    ap.add_argument("--gls", required=True, metavar="ID", help="sim/work/gls.<id>")
    ap.add_argument("--gls-ascon-comum", metavar="ID",
                    help="GLS do v1.2 com AD antecipado e latência RTL v12e")
    ap.add_argument("--latency", required=True, metavar="ID", help="sim/work/latency.<id>")
    ap.add_argument("--out", default="results/synthesis",
                    help="diretório de saída relativo à raiz (padrão: results/synthesis)")
    args = ap.parse_args()

    dc100, dc20 = pairs(args.dc_100, "--dc-100"), pairs(args.dc_20, "--dc-20")
    fmax_ids, fm_ids = pairs(args.fmax, "--fmax"), pairs(args.fm, "--fm")
    power_ids = pairs(args.power, "--power")
    lat_run = run_dir("sim/work", args.latency)

    lat_rows = read_table(lat_run / "latency.csv", ",")
    grid_rows = read_table(lat_run / "latency_grid.csv", ",")
    lat_summary = read_text(lat_run / "latency_summary.txt")
    if "[LAT] PASS" not in lat_summary:
        die("latency_summary.txt sem [LAT] PASS")
    check_steady(lat_rows, grid_rows)

    data = {}
    for top in TOPS:
        gls_id = (args.gls_ascon_comum or args.gls) if top == "ascon" else args.gls
        gls_run = run_dir("sim/work", gls_id)
        common = top == "ascon" and bool(args.gls_ascon_comum)
        if common and "[TB] AD_MODE: EAGER" not in read_text(gls_run / top / "simulation.log").splitlines():
            die(f"{gls_id}: AD antecipado ausente na GLS do v1.2")
        inputs = read_kv(gls_run / "inputs.tsv")
        input_key = "dc_run_ascon" if top == "ascon" else "dc_run_aead128"
        if inputs.get(input_key) != dc100[top]:
            die(f"{gls_id}: usou {inputs.get(input_key)} para {top}, esperado {dc100[top]}")
        d = {"lat": latency_stats(lat_rows, top, common)}
        d["dc_100ns"] = dc_scenario(dc100[top], top, 100.0)
        d["dc_20ns"] = dc_scenario(dc20[top], top, 20.0)
        library = d["dc_100ns"]["library_sha256"]

        # Frequência máxima: menor período MEDIDO com WNS >= 0 entre todos os
        # pontos da busca (o compile_ultra não é monotônico no período).
        frun = run_dir("syn/log", fmax_ids[top])
        fstat = read_kv(frun / "status.tsv")
        if f"[FMAX] PASS: {top}" not in read_text(frun / "fmax.log").splitlines():
            die(f"{fmax_ids[top]}: fmax.log sem [FMAX] PASS")
        fpoints = read_table(frun / "fmax.tsv")
        for point in fpoints:
            met = float(point["wns_ns"]) >= 0
            if point["result"] != ("met" if met else "violated"):
                die(f"{fmax_ids[top]}: resultado incoerente em {point['period_ns']} ns")
        met_points = [p for p in fpoints if p["result"] == "met"]
        if not met_points:
            die(f"{fmax_ids[top]}: nenhum ponto atende setup")
        best = min(met_points, key=lambda p: float(p["period_ns"]))
        if best["dc_run"] != fstat["dc_run"] or \
                abs(float(best["period_ns"]) - float(fstat["min_period_ns"])) > 1e-6:
            die(f"{fmax_ids[top]}: status.tsv não aponta o menor período medido que "
                f"atende setup ({best['period_ns']} ns, {best['dc_run']})")
        d["fmax"] = dc_scenario(best["dc_run"], top, float(best["period_ns"]))
        f = d["fmax"]
        if abs(f["cell_area"] - float(best["cell_area"])) > 0.01:
            die(f"{fmax_ids[top]}: fmax.tsv difere do DC_RUN {best['dc_run']}")
        below = [p for p in fpoints if p["result"] == "violated" and
                 float(p["period_ns"]) < f["period_ns"]]
        neighbor = max(below, key=lambda p: float(p["period_ns"])) if below else None
        f["violated_period_ns"] = float(neighbor["period_ns"]) if neighbor else float("nan")
        f["violated_wns_ns"] = float(neighbor["wns_ns"]) if neighbor else float("nan")
        f["resolution_ns"] = float(fstat["resolution_ns"])
        f["points"] = len(fpoints)
        f["violated_above_min"] = sum(1 for p in fpoints if p["result"] == "violated" and
                                      float(p["period_ns"]) > f["period_ns"])
        d["fmax_points"] = fpoints

        frun_fm = run_dir("syn/log", fm_ids[top])
        d["fm"] = read_kv(frun_fm / "status.tsv")
        fm = d["fm"]
        if fm.get("top") != top or fm.get("dc_run") != dc100[top]:
            die(f"{fm_ids[top]}: Formality usou {fm.get('dc_run')}, não {dc100[top]}")
        if fm.get("verify") != "succeeded" or any(
                fm.get(k) != "0" for k in ("failing_points", "unverified_points",
                                           "aborted_points")):
            die(f"{fm_ids[top]}: Formality não aprovado (verify={fm.get('verify')}, "
                f"falhos={fm.get('failing_points')}, "
                f"não verificados={fm.get('unverified_points')}, "
                f"abortados={fm.get('aborted_points')})")
        if f"[FM] PASS: {top}" not in read_text(frun_fm / "fm.log").splitlines():
            die(f"{fm_ids[top]}: fm.log sem [FM] PASS")
        for kind in ("netlist", "svf"):
            if fm.get(f"{kind}_sha256") != d["dc_100ns"]["artifacts"][kind]:
                die(f"{fm_ids[top]}: {kind} verificado difere do registrado em {dc100[top]}")

        d["gls"] = parse_gls(gls_run, top)
        gls = d["gls"]
        if gls["dc_run"] != dc100[top]:
            die(f"GLS {top}: simulou {gls['dc_run']}, esperado {dc100[top]}")
        for kind in ("netlist", "sdf"):
            if gls[f"{kind}_sha256"] != d["dc_100ns"]["artifacts"][kind]:
                die(f"GLS {top}: {kind} simulado difere do registrado em {dc100[top]}")
        if abs(gls["clock_period_ns"] - d["dc_100ns"]["period_ns"]) > 1e-6:
            die(f"GLS {top}: relógio de {gls['clock_period_ns']:g} ns na simulação, "
                f"netlist mapeada a {d['dc_100ns']['period_ns']:g} ns")
        if gls["operations"] != len(lat_rows) or gls["passed"] != gls["operations"] or \
                gls["failed"] != 0 or gls["timing_violations"] != 0:
            die(f"GLS {top}: {gls['passed']}/{gls['operations']} aprovadas, "
                f"{gls['failed']} falhas, {gls['timing_violations']} violações de "
                f"temporização (esperado {len(lat_rows)}/{len(lat_rows)}, 0, 0)")
        window_cycles = gls["window_ns"] / gls["clock_period_ns"] / gls["operations"]
        if abs(window_cycles - d["lat"]["total"][1]) > MAX_WINDOW_DELTA_CYCLES:
            die(f"GLS {top}: janela de {window_cycles:.2f} ciclos/op, RTL mede "
                f"{d['lat']['total'][1]:.2f}; as janelas não são equivalentes")

        d["power"] = parse_power(run_dir("syn/log", power_ids[top]), top)
        pw = d["power"]
        mismatch = [k for k, ok in (
            ("topo", pw["top"] == top),
            ("DC_RUN", pw["dc_run"] == dc100[top]),
            ("execução GLS", pw["gls_run"] == gls_id),
            ("hash do SAIF", pw["saif_sha256"] == gls["saif_sha256"]),
            ("hash do DDC", pw["ddc_sha256"] == d["dc_100ns"]["artifacts"]["ddc"]),
            ("instância do SAIF", pw["saif_instance"] == gls["saif_instance"]),
            ("período", abs(pw["clock_period_ns"] - gls["clock_period_ns"]) < 1e-6))
            if not ok]
        if mismatch:
            die(f"{power_ids[top]}: potência não corresponde à GLS/netlist "
                f"({', '.join(mismatch)})")
        if pw["nets_annotated_pct"] < MIN_SAIF_ANNOTATION_PCT:
            die(f"{power_ids[top]}: só {pw['nets_annotated_pct']} % das nets anotadas")

        for label, digest in (("DC 20 ns", d["dc_20ns"]["library_sha256"]),
                              ("DC fmax", f["library_sha256"]),
                              ("Formality", fm.get("library_sha256")),
                              ("potência", pw["library_sha256"])):
            if digest != library:
                die(f"{top}: biblioteca de {label} difere da síntese de 100 ns")
        base = d["dc_100ns"]
        d["blocks"] = blocks_for(top, base["hier"], base["ff"], base["cell_area"],
                                 base["seq_cells"])
        data[top] = d
    if data["ascon"]["dc_100ns"]["library_sha256"] != \
            data["ascon_aead128"]["dc_100ns"]["library_sha256"]:
        die("os dois topos foram mapeados com bibliotecas diferentes")
    out_dir = ROOT / args.out
    tab_dir = out_dir / "tabelas"
    tab_dir.mkdir(parents=True, exist_ok=True)

    # --- métricas derivadas -------------------------------------------------
    for top in TOPS:
        d = data[top]
        lat, pw, gls = d["lat"], d["power"], d["gls"]
        bits, cycles = STEADY[top]
        d["steady_bpc"] = bits / cycles
        for scen in ("dc_100ns", "dc_20ns", "fmax"):
            s = d[scen]
            s["area_ge"] = s["cell_area"] / GE_UM2
            s["area_vs_100_pct"] = 100 * (s["cell_area"] / d["dc_100ns"]["cell_area"] - 1)
            s["thr_steady"] = d["steady_bpc"] * s["freq_mhz"]
            s["thr_mean_pt"] = lat["mean_pt_bpc"] * s["freq_mhz"]
            s["thr_mean_adpt"] = lat["mean_adpt_bpc"] * s["freq_mhz"]
            s["thr_max_pt"] = lat["max_pt_bpc"] * s["freq_mhz"]
            s["eff_steady"] = s["thr_steady"] / (s["area_ge"] / 1000)
            s["eff_mean_pt"] = s["thr_mean_pt"] / (s["area_ge"] / 1000)
            s["lat_mean_ns"] = lat["total"][1] * s["period_ns"]
        n_ops = gls["operations"]
        e = {}
        for kind, p in (("total", pw["total_uw"]), ("dyn", pw["dynamic_uw"]),
                        ("leak", pw["leakage_uw"])):
            e[f"gls_op_{kind}"] = p * gls["window_ns"] / n_ops * 1e-3
            e[f"gls_bit_pt_{kind}"] = p * gls["window_ns"] / lat["pt_bits"] * 1e-3
            e[f"gls_bit_adpt_{kind}"] = p * gls["window_ns"] / lat["adpt_bits"] * 1e-3
        e["gls_cycles_per_op"] = gls["window_ns"] / gls["clock_period_ns"] / n_ops
        d["energy"] = e

    # --- ppa.csv -------------------------------------------------------------
    columns = [
        "top", "cenario", "dc_run", "clock_period_ns", "clock_freq_mhz", "wns_ns",
        "whs_ns", "cell_area_um2", "cell_area_ge", "sequential_area_um2",
        "combinational_area_um2", "sequential_area_pct", "bufinv_area_um2",
        "net_interconnect_area_wlm_um2", "leaf_cells", "sequential_cells",
        "combinational_cells", "bufinv_cells", "area_vs_100ns_pct",
        "crit_startpoint", "crit_endpoint", "crit_arrival_ns", "crit_logic_levels",
        "max_transition_violations", "max_transition_worst_slack_ns",
        "max_capacitance_violations", "max_capacitance_worst_slack_ns",
        "library_sha256", "fmax_criterion", "fmax_points", "fmax_resolution_ns",
        "fmax_violated_period_ns", "fmax_violated_wns_ns", "fmax_violated_above_min",
        "latency_min_cycles", "latency_mean_cycles", "latency_max_cycles",
        "latency_mean_ns", "steady_bits_per_cycle", "mean_pt_bits_per_cycle",
        "mean_adpt_bits_per_cycle", "max_pt_bits_per_cycle", "max_adpt_bits_per_cycle",
        "throughput_steady_mbps", "throughput_mean_pt_mbps", "throughput_mean_adpt_mbps",
        "throughput_max_pt_mbps", "efficiency_steady_mbps_per_kge",
        "efficiency_mean_pt_mbps_per_kge",
        "power_clock_mhz", "power_internal_uw", "power_switching_uw", "power_dynamic_uw",
        "power_leakage_uw", "power_total_uw", "power_leakage_pct",
        "power_clock_network_uw", "power_register_uw", "power_combinational_uw",
        "saif_nets_annotated_pct", "saif_nets_total", "saif_conflicts", "saif_sha256",
        "gls_window_ns", "gls_operations",
        "gls_cycles_per_op", "gls_passed", "gls_failed", "gls_timing_violations",
        "energy_op_gls_total_pj", "energy_op_gls_dynamic_pj", "energy_op_gls_leakage_pj",
        "energy_bit_pt_gls_total_pj", "energy_bit_pt_gls_dynamic_pj",
        "energy_bit_adpt_gls_total_pj", "energy_bit_adpt_gls_dynamic_pj",
        "fm_passing_points", "fm_failing_points", "fm_unverified_points",
        "fm_aborted_points",
    ]
    rows = []
    for top in TOPS:
        d = data[top]
        lat = d["lat"]
        for scen in ("dc_100ns", "dc_20ns", "fmax"):
            s = d[scen]
            row = {
                "top": top, "cenario": scen, "dc_run": s["dc_run"],
                "clock_period_ns": f"{s['period_ns']:g}",
                "clock_freq_mhz": f"{s['freq_mhz']:.4f}",
                "wns_ns": f"{s['wns_ns']:.6g}", "whs_ns": f"{s['whs_ns']:.6g}",
                "cell_area_um2": f"{s['cell_area']:.4f}",
                "cell_area_ge": f"{s['area_ge']:.1f}",
                "sequential_area_um2": f"{s['seq_area']:.4f}",
                "combinational_area_um2": f"{s['comb_area']:.4f}",
                "sequential_area_pct": f"{100 * s['seq_area'] / s['cell_area']:.2f}",
                "bufinv_area_um2": f"{s['bufinv_area']:.4f}",
                "net_interconnect_area_wlm_um2": f"{s['net_area']:.4f}",
                "leaf_cells": s["leaf_cells"], "sequential_cells": s["seq_cells"],
                "combinational_cells": s["comb_cells"], "bufinv_cells": s["bufinv_cells"],
                "area_vs_100ns_pct": f"{s['area_vs_100_pct']:.2f}",
                "crit_startpoint": s["timing"]["start"],
                "crit_endpoint": s["timing"]["end"],
                "crit_arrival_ns": f"{s['timing']['arrival']:.2f}",
                "crit_logic_levels": f"{s['qor']['levels']:g}",
                "max_transition_violations": s["drc"]["max_transition_violations"],
                "max_transition_worst_slack_ns": f"{s['drc']['max_transition_worst_slack']:g}",
                "max_capacitance_violations": s["drc"]["max_capacitance_violations"],
                "max_capacitance_worst_slack_ns":
                    f"{s['drc']['max_capacitance_worst_slack']:g}",
                "library_sha256": s["library_sha256"],
                "latency_min_cycles": lat["total"][0],
                "latency_mean_cycles": f"{lat['total'][1]:.4f}",
                "latency_max_cycles": lat["total"][2],
                "latency_mean_ns": f"{s['lat_mean_ns']:.2f}",
                "steady_bits_per_cycle": f"{d['steady_bpc']:.4f}",
                "mean_pt_bits_per_cycle": f"{lat['mean_pt_bpc']:.4f}",
                "mean_adpt_bits_per_cycle": f"{lat['mean_adpt_bpc']:.4f}",
                "max_pt_bits_per_cycle": f"{lat['max_pt_bpc']:.4f}",
                "max_adpt_bits_per_cycle": f"{lat['max_adpt_bpc']:.4f}",
                "throughput_steady_mbps": f"{s['thr_steady']:.2f}",
                "throughput_mean_pt_mbps": f"{s['thr_mean_pt']:.2f}",
                "throughput_mean_adpt_mbps": f"{s['thr_mean_adpt']:.2f}",
                "throughput_max_pt_mbps": f"{s['thr_max_pt']:.2f}",
                "efficiency_steady_mbps_per_kge": f"{s['eff_steady']:.3f}",
                "efficiency_mean_pt_mbps_per_kge": f"{s['eff_mean_pt']:.3f}",
            }
            if scen == "fmax":
                row.update({
                    "fmax_criterion": "menor período medido com WNS >= 0",
                    "fmax_points": s["points"],
                    "fmax_resolution_ns": f"{s['resolution_ns']:g}",
                    "fmax_violated_period_ns": f"{s['violated_period_ns']:g}",
                    "fmax_violated_wns_ns": f"{s['violated_wns_ns']:.6g}",
                    "fmax_violated_above_min": s["violated_above_min"]})
            if scen == "dc_100ns":
                pw, gls, e, fm = d["power"], d["gls"], d["energy"], d["fm"]
                row.update({
                    "power_clock_mhz": f"{1000 / pw['clock_period_ns']:g}",
                    "power_internal_uw": f"{pw['internal_uw']:.4f}",
                    "power_switching_uw": f"{pw['switching_uw']:.4f}",
                    "power_dynamic_uw": f"{pw['dynamic_uw']:.4f}",
                    "power_leakage_uw": f"{pw['leakage_uw']:.4f}",
                    "power_total_uw": f"{pw['total_uw']:.4f}",
                    "power_leakage_pct": f"{100 * pw['leakage_uw'] / pw['total_uw']:.2f}",
                    "power_clock_network_uw": f"{pw['groups']['clock_network']:.4f}",
                    "power_register_uw": f"{pw['groups']['register']:.4f}",
                    "power_combinational_uw": f"{pw['groups']['combinational']:.4f}",
                    "saif_nets_annotated_pct": f"{pw['nets_annotated_pct']:.2f}",
                    "saif_nets_total": pw["nets_total"],
                    "saif_conflicts": pw["saif_conflicts"],
                    "saif_sha256": pw["saif_sha256"],
                    "gls_window_ns": f"{gls['window_ns']:.3f}",
                    "gls_operations": gls["operations"],
                    "gls_cycles_per_op": f"{e['gls_cycles_per_op']:.4f}",
                    "gls_passed": gls["passed"], "gls_failed": gls["failed"],
                    "gls_timing_violations": gls["timing_violations"],
                    "energy_op_gls_total_pj": f"{e['gls_op_total']:.3f}",
                    "energy_op_gls_dynamic_pj": f"{e['gls_op_dyn']:.3f}",
                    "energy_op_gls_leakage_pj": f"{e['gls_op_leak']:.3f}",
                    "energy_bit_pt_gls_total_pj": f"{e['gls_bit_pt_total']:.4f}",
                    "energy_bit_pt_gls_dynamic_pj": f"{e['gls_bit_pt_dyn']:.4f}",
                    "energy_bit_adpt_gls_total_pj": f"{e['gls_bit_adpt_total']:.4f}",
                    "energy_bit_adpt_gls_dynamic_pj": f"{e['gls_bit_adpt_dyn']:.4f}",
                    "fm_passing_points": fm["passing_points"],
                    "fm_failing_points": fm["failing_points"],
                    "fm_unverified_points": fm["unverified_points"],
                    "fm_aborted_points": fm.get("aborted_points", ""),
                })
            rows.append(row)
    with open(out_dir / "ppa.csv", "w", newline="") as fh:
        writer = csv.DictWriter(fh, fieldnames=columns, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)

    with open(out_dir / "ppa_blocos.csv", "w", newline="") as fh:
        writer = csv.writer(fh, lineterminator="\n")
        writer.writerow(["top", "dc_run", "grupo", "bloco", "instancias", "area_um2",
                         "area_ge", "area_pct", "combinational_um2", "sequential_um2",
                         "flip_flops"])
        for top in TOPS:
            d = data[top]
            total = d["dc_100ns"]["cell_area"]
            group_of = {k: g for g, _, m in GROUPS for k in m[top]}
            for key, b in d["blocks"].items():
                writer.writerow([top, d["dc_100ns"]["dc_run"], group_of[key], key,
                                 b["instances"], f"{b['total']:.4f}",
                                 f"{b['total'] / GE_UM2:.1f}",
                                 f"{100 * b['total'] / total:.2f}", f"{b['comb']:.4f}",
                                 f"{b['seq']:.4f}", b["ff"]])

    # --- tabelas LaTeX -------------------------------------------------------
    A, B = data["ascon"], data["ascon_aead128"]
    a1, b1 = A["dc_100ns"], B["dc_100ns"]
    ge_note = (f"1\\,GE = área da \\texttt{{NAND2X1\\_HVT}} = {num(GE_UM2, 5)}\\,{UM2}; "
               f"biblioteca {LIBRARY}; área de células, sem interconexão.")

    def row3(label, a, b, nd=2, rnd=2, show_ratio=True):
        return [label, num(a, nd), num(b, nd), ratio(b, a, rnd) if show_ratio else "---"]

    body = [
        row3(f"Área total de células ({UM2})", a1["cell_area"], b1["cell_area"], 1),
        row3("Área total (GE)", a1["area_ge"], b1["area_ge"], 0),
        row3(f"Área sequencial ({UM2})", a1["seq_area"], b1["seq_area"], 1),
        row3("Área sequencial (\\%)", 100 * a1["seq_area"] / a1["cell_area"],
             100 * b1["seq_area"] / b1["cell_area"], 1, show_ratio=False),
        row3(f"Área combinacional ({UM2})", a1["comb_area"], b1["comb_area"], 1),
        row3(f"\\quad dos quais \\textit{{buffers}}/inversores ({UM2})",
             a1["bufinv_area"], b1["bufinv_area"], 1),
        row3("Células (total)", a1["leaf_cells"], b1["leaf_cells"], 0),
        row3("Células sequenciais (\\textit{flip-flops})", a1["seq_cells"],
             b1["seq_cells"], 0),
        row3("Células combinacionais", a1["comb_cells"], b1["comb_cells"], 0),
        row3("\\quad das quais \\textit{buffers}/inversores", a1["bufinv_cells"],
             b1["bufinv_cells"], 0),
    ]
    (tab_dir / "tab_area.tex").write_text(table(
        "tab:area", "Área e células após o mapeamento a 100\\,ns",
        "lrrr", ["Métrica & v1.2 & AEAD128 & AEAD128/v1.2 \\\\"], body,
        [ge_note, "\\texttt{compile\\_ultra -no\\_autoungroup} com período de 100\\,ns "
         f"(execuções {tt(a1['dc_run'])} e {tt(b1['dc_run'])}); "
         "área combinacional = total $-$ sequencial."]))

    # área por blocos comparáveis
    body = []
    for gkey, glabel, members in GROUPS:
        cells = [glabel]
        vals = {}
        for top in TOPS:
            d = data[top]
            tot = sum(d["blocks"][k]["total"] for k in members[top])
            ff = sum(d["blocks"][k]["ff"] for k in members[top])
            vals[top] = tot
            if members[top]:
                cells += [num(tot, 1), num(100 * tot / d["dc_100ns"]["cell_area"], 1),
                          num(ff, 0)]
            else:
                cells += ["---", "---", "---"]
        # razão omitida quando o bloco do v1.2 é desprezível (< 1 % da área)
        cells.append(ratio(vals["ascon_aead128"], vals["ascon"],
                           floor=0.01 * a1["cell_area"]))
        body.append(cells)
    body.append("\\midrule")
    body.append(["Total", num(a1["cell_area"], 1), num(100.0, 1), num(a1["seq_cells"], 0),
                 num(b1["cell_area"], 1), num(100.0, 1), num(b1["seq_cells"], 0),
                 ratio(b1["cell_area"], a1["cell_area"])])
    n_perm = sum(1 for p in B["dc_100ns"]["hier"] if p.endswith("/permutation"))
    (tab_dir / "tab_area_blocos.tex").write_text(table(
        "tab:area-blocos", "Área por bloco funcional comparável a 100\\,ns",
        "lrrrrrrr",
        ["& \\multicolumn{3}{c}{v1.2} & \\multicolumn{3}{c}{AEAD128} & \\\\",
         "\\cmidrule(lr){2-4}\\cmidrule(lr){5-7}",
         f"Bloco & {UM2} & \\% & FF & {UM2} & \\% & FF & Razão \\\\"], body,
        [ge_note,
         "Áreas pela coluna \\textit{Absolute Total} de \\texttt{report\\_area "
         "-hierarchy} para blocos folha e pelas colunas locais (combinacional + "
         "não combinacional) para blocos com filhos; FF = \\textit{flip-flops} "
         f"contados em \\texttt{{report\\_reference}}. O AEAD128 tem {n_perm} "
         "instâncias da permutação (\\textit{datapath} e inicialização), de modo que "
         "rodada, registrador da permutação e contador aparecem em dobro; além "
         "dos registradores internos das permutações, o \\textit{datapath} e a "
         "inicialização mantêm cada um um estado próprio de 320\\,b (4 registradores "
         "de 320\\,b no AEAD128 contra 1 no v1.2). Razão omitida quando o bloco do "
         "v1.2 tem menos de 1\\,\\% da área. O "
         "controlador do AEAD128 inclui registradores de 128\\,b de dado, chave, "
         "texto cifrado e tag, que no v1.2 ficam no caminho de dados ou no "
         "\\textit{host}."]))

    # detalhamento hierárquico
    body = []
    for top in TOPS:
        d = data[top]
        body.append(f"\\multicolumn{{6}}{{l}}{{\\textbf{{{NAME[top]}}}}} \\\\")
        for key, b in d["blocks"].items():
            body.append([b["label"], num(b["total"], 1),
                         num(100 * b["total"] / d["dc_100ns"]["cell_area"], 1),
                         num(b["comb"], 1), num(b["seq"], 1), num(b["ff"], 0)])
        body.append(["\\textit{Total}", num(d["dc_100ns"]["cell_area"], 1), num(100.0, 1),
                     num(d["dc_100ns"]["comb_area"], 1), num(d["dc_100ns"]["seq_area"], 1),
                     num(d["dc_100ns"]["seq_cells"], 0)])
        if top != TOPS[-1]:
            body.append("\\midrule")
    (tab_dir / "tab_area_hierarquia.tex").write_text(table(
        "tab:area-hierarquia", "Área por bloco da hierarquia sintetizada a 100\\,ns",
        "lrrrrr",
        [f"Bloco & Total ({UM2}) & \\% & Comb. ({UM2}) & Seq. ({UM2}) & FF \\\\"], body,
        [ge_note, "Blocos sem filhos usam o \\textit{Absolute Total}; blocos com filhos "
         "(topo, controlador, \\textit{datapath}, inicialização e permutações do "
         "AEAD128) usam só a área local, e os filhos aparecem em linhas próprias."]))

    # temporização
    fa, fb = A["fmax"], B["fmax"]

    def area_delta(s):
        return f"{num(s['cell_area'], 1)} ({num(s['area_vs_100_pct'], 1, sign=True)}\\,\\%)"

    pcol = "\\multicolumn{1}{p{4.1cm}}{\\footnotesize "

    def drc(s_, rule):
        n = s_["drc"][f"{rule}_violations"]
        return "0" if n == 0 else f"{n} ({num(s_['drc'][f'{rule}_worst_slack'], 2, sign=True)})"

    body = [
        ["Menor período medido com WNS $\\geq 0$ (ns)", num(fa["period_ns"], 1),
         num(fb["period_ns"], 1)],
        ["Frequência nesse ponto (MHz)", num(fa["freq_mhz"], 2), num(fb["freq_mhz"], 2)],
        ["WNS nesse ponto (ns)", num(fa["wns_ns"], 4), num(fb["wns_ns"], 4)],
        ["Maior período medido abaixo dele com WNS $< 0$ (ns)",
         num(fa["violated_period_ns"], 1), num(fb["violated_period_ns"], 1)],
        ["\\quad WNS nesse período (ns)", num(fa["violated_wns_ns"], 4),
         num(fb["violated_wns_ns"], 4)],
        ["Pontos sintetizados na busca", str(fa["points"]), str(fb["points"])],
        ["\\quad violados acima do ponto escolhido", str(fa["violated_above_min"]),
         str(fb["violated_above_min"])],
        ["Níveis lógicos do caminho crítico", num(fa["qor"]["levels"], 0),
         num(fb["qor"]["levels"], 0)],
        ["Início do caminho crítico", pcol + tt(fa["timing"]["start"]) + "}",
         pcol + tt(fb["timing"]["start"]) + "}"],
        ["Fim do caminho crítico", pcol + tt(fa["timing"]["end"]) + "}",
         pcol + tt(fb["timing"]["end"]) + "}"],
        ["\\textit{Max transition} violada no ponto (nets; pior folga, ns)",
         drc(fa, "max_transition"), drc(fb, "max_transition")],
        ["\\textit{Max capacitance} violada no ponto (nets; pior folga, fF)",
         drc(fa, "max_capacitance"), drc(fb, "max_capacitance")],
        "\\midrule",
        ["Chegada no caminho crítico a 100\\,ns (ns)", num(a1["timing"]["arrival"], 2),
         num(b1["timing"]["arrival"], 2)],
        ["WNS a 100\\,ns (ns)", num(a1["wns_ns"], 2), num(b1["wns_ns"], 2)],
        ["\\textit{Max transition} violada a 100\\,ns (nets; pior folga, ns)",
         drc(a1, "max_transition"), drc(b1, "max_transition")],
        ["WNS a 20\\,ns (ns)", num(A["dc_20ns"]["wns_ns"], 4),
         num(B["dc_20ns"]["wns_ns"], 4)],
        "\\midrule",
        [f"Área a 100\\,ns ({UM2})", num(a1["cell_area"], 1), num(b1["cell_area"], 1)],
        [f"Área a 20\\,ns ({UM2})", area_delta(A["dc_20ns"]), area_delta(B["dc_20ns"])],
        [f"Área no melhor ponto ({UM2})", area_delta(fa), area_delta(fb)],
        ["Área no melhor ponto (kGE)", num(fa["area_ge"] / 1000, 2),
         num(fb["area_ge"] / 1000, 2)],
    ]
    (tab_dir / "tab_timing.tex").write_text(table(
        "tab:timing", "Desempenho temporal e custo de área com a frequência",
        "lrr", ["Métrica & v1.2 & AEAD128 \\\\"], body,
        ["Critério: setup (WNS $\\geq 0$) na síntese lógica. A busca (estimativa por "
         "sobre-restrição seguida de grades paralelas de 0,5 e "
         f"{num(fa['resolution_ns'], 1)}\\,ns perto da fronteira) escolhe onde sintetizar; o "
         "valor publicado é o menor período medido que atende setup entre todos os "
         "pontos, e não um mínimo garantido: o \\texttt{compile\\_ultra} reotimiza a "
         "lógica a cada período e não é monotônico, de modo que períodos menores não "
         "amostrados podem fechar. Frequência = 1000/período. As violações de "
         "\\textit{max transition} e \\textit{max capacitance} são regras de projeto "
         "não corrigidas pelo mapeamento e não entram no critério. Variação de área entre parênteses "
         "relativa a 100\\,ns. Restrições de E/S idênticas (SDC canônico); incerteza "
         f"de relógio de 0,25\\,ns. {ge_note}"]))

    # latência por fase
    body = []
    for phase, label in PHASES:
        if phase == "total":
            body.append("\\midrule")
        cells = [label]
        for top in TOPS:
            mn, mean, mx, _ = data[top]["lat"][phase]
            cells += [num(mn, 0), num(mean, 2), num(mx, 0)]
        body.append(cells)
    body.append(["Total médio na fmax (ns)",
                 f"\\multicolumn{{3}}{{c}}{{{num(fa['lat_mean_ns'], 1)}}}",
                 f"\\multicolumn{{3}}{{c}}{{{num(fb['lat_mean_ns'], 1)}}}"])
    body.append(["Total médio a 10\\,MHz ($\\mu$s)",
                 f"\\multicolumn{{3}}{{c}}{{{num(a1['lat_mean_ns'] / 1000, 2)}}}",
                 f"\\multicolumn{{3}}{{c}}{{{num(b1['lat_mean_ns'] / 1000, 2)}}}"])
    lat_a = A["lat"]
    (tab_dir / "tab_latencia.tex").write_text(table(
        "tab:latencia", "Latência em ciclos por fase no conjunto comum de 800 operações",
        "lrrrrrr",
        ["& \\multicolumn{3}{c}{v1.2} & \\multicolumn{3}{c}{AEAD128} \\\\",
         "\\cmidrule(lr){2-4}\\cmidrule(lr){5-7}",
         "Fase & mín. & méd. & máx. & mín. & méd. & máx. \\\\"], body,
        ["Ciclos medidos na simulação RTL (\\texttt{"
         + args.latency.replace("_", "\\_") + "}), do início aceito até "
         "\\texttt{end\\_tag\\_o}, para os 800 pares (AD, PT) sem preenchimento "
         "extraídos dos vetores do v1.2 (AD de 1 a 32\\,B e PT de 8 a 32\\,B; "
         f"{num(lat_a['adpt_bits'] / 8 - lat_a['pt_bits'] / 8, 0)}\\,B de AD e "
         f"{num(lat_a['pt_bits'] / 8, 0)}\\,B de PT no total). O v1.2 recebe blocos de "
         "64\\,b já preenchidos pelo \\textit{host}; o AEAD128 preenche internamente. "
         "Total na fmax = ciclos médios $\\times$ menor período medido que atende setup."]))

    # vazão
    def row_v(label, fa_, fb_, nd=2, rnd=True):
        a, b = fa_, fb_
        return [label, num(a, nd), num(b, nd), ratio(b, a) if rnd else "---"]

    sa, sb = STEADY["ascon"], STEADY["ascon_aead128"]
    lb = B["lat"]
    body = [
        ["Bloco em regime (bits/ciclos)", f"{sa[0]}/{sa[1]}", f"{sb[0]}/{sb[1]}", "---"],
        row_v("Vazão em regime (bit/ciclo)", A["steady_bpc"], B["steady_bpc"]),
        row_v("Vazão média no conjunto, PT (bit/ciclo)", lat_a["mean_pt_bpc"],
              lb["mean_pt_bpc"], 3),
        row_v("Vazão média no conjunto, AD+PT (bit/ciclo)", lat_a["mean_adpt_bpc"],
              lb["mean_adpt_bpc"], 3),
        row_v("Vazão máxima no conjunto, PT (bit/ciclo)", lat_a["max_pt_bpc"],
              lb["max_pt_bpc"], 3),
        row_v("Vazão máxima no conjunto, AD+PT (bit/ciclo)", lat_a["max_adpt_bpc"],
              lb["max_adpt_bpc"], 3),
        "\\midrule",
        row_v("fmax (MHz)", fa["freq_mhz"], fb["freq_mhz"]),
        row_v("Vazão em regime na fmax (Mbit/s)", fa["thr_steady"], fb["thr_steady"], 1),
        row_v("Vazão média PT na fmax (Mbit/s)", fa["thr_mean_pt"], fb["thr_mean_pt"], 1),
        row_v("Área na fmax (kGE)", fa["area_ge"] / 1000, fb["area_ge"] / 1000),
        row_v("Eficiência em regime na fmax (Mbit/s/kGE)", fa["eff_steady"],
              fb["eff_steady"]),
        row_v("Eficiência média PT na fmax (Mbit/s/kGE)", fa["eff_mean_pt"],
              fb["eff_mean_pt"]),
        "\\midrule",
        row_v("Vazão em regime a 10\\,MHz (Mbit/s)", a1["thr_steady"], b1["thr_steady"]),
        row_v("Vazão média PT a 10\\,MHz (Mbit/s)", a1["thr_mean_pt"], b1["thr_mean_pt"]),
        row_v("Eficiência em regime a 10\\,MHz (Mbit/s/kGE)", a1["eff_steady"],
              b1["eff_steady"], 3),
    ]
    (tab_dir / "tab_vazao.tex").write_text(table(
        "tab:vazao", "Vazão e eficiência de área",
        "lrrr", ["Métrica & v1.2 & AEAD128 & AEAD128/v1.2 \\\\"], body,
        ["Vazão em regime = bits por bloco/ciclos por bloco de texto claro (v1.2: "
         "64\\,b com $p^6$ em 8 ciclos; AEAD128: 128\\,b com $p^8$ em 13 ciclos). "
         "Vazão média = soma dos bits/soma dos ciclos totais das 800 operações; "
         "máxima = maior razão bits/ciclos entre as operações (PT: v1.2 em "
         f"AD={lat_a['max_pt_at'][0]}\\,B e PT={lat_a['max_pt_at'][1]}\\,B; AEAD128 em "
         f"AD={lb['max_pt_at'][0]}\\,B e PT={lb['max_pt_at'][1]}\\,B). "
         "Mbit/s = bit/ciclo $\\times$ f (MHz); eficiência = Mbit/s/kGE com a área do "
         "mesmo cenário (fmax: netlist do menor período medido que atende setup; 10\\,MHz: netlist de "
         f"100\\,ns). {ge_note}"]))

    # potência e energia
    pa, pb = A["power"], B["power"]
    ea, eb = A["energy"], B["energy"]
    body = [
        row_v("Potência interna ($\\mu$W)", pa["internal_uw"], pb["internal_uw"]),
        row_v("Potência de chaveamento ($\\mu$W)", pa["switching_uw"], pb["switching_uw"]),
        row_v("Potência dinâmica ($\\mu$W)", pa["dynamic_uw"], pb["dynamic_uw"]),
        row_v("Potência de fuga ($\\mu$W)", pa["leakage_uw"], pb["leakage_uw"]),
        row_v("Potência total ($\\mu$W)", pa["total_uw"], pb["total_uw"]),
        row_v("Fração de fuga (\\%)", 100 * pa["leakage_uw"] / pa["total_uw"],
              100 * pb["leakage_uw"] / pb["total_uw"], 1, False),
        row_v("\\quad rede de relógio, dinâmica ($\\mu$W)",
              pa["groups"]["clock_network"], pb["groups"]["clock_network"]),
        row_v("Conflitos de atividade no SAIF (PWR-19)", pa["saif_conflicts"],
              pb["saif_conflicts"], 0),
        "\\midrule",
        row_v("Soma das janelas ativas na GLS ($\\mu$s)", A["gls"]["window_ns"] / 1000,
              B["gls"]["window_ns"] / 1000),
        row_v("Ciclos por operação nas janelas", ea["gls_cycles_per_op"],
              eb["gls_cycles_per_op"]),
        row_v("Ciclos médios por operação (RTL)", A["lat"]["total"][1],
              B["lat"]["total"][1]),
        row_v("Energia por operação, total (pJ)", ea["gls_op_total"], eb["gls_op_total"], 1),
        row_v("Energia por operação, dinâmica (pJ)", ea["gls_op_dyn"], eb["gls_op_dyn"], 1),
        row_v("Energia por operação, fuga (pJ)", ea["gls_op_leak"], eb["gls_op_leak"], 1),
        row_v("Energia por bit de PT, total (pJ/bit)", ea["gls_bit_pt_total"],
              eb["gls_bit_pt_total"]),
        row_v("Energia por bit de PT, dinâmica (pJ/bit)", ea["gls_bit_pt_dyn"],
              eb["gls_bit_pt_dyn"]),
        row_v("Energia por bit de AD+PT, total (pJ/bit)", ea["gls_bit_adpt_total"],
              eb["gls_bit_adpt_total"]),
    ]
    (tab_dir / "tab_potencia.tex").write_text(table(
        "tab:potencia", "Potência a 10\\,MHz e energia por operação e por bit",
        "lrrr", ["Métrica & v1.2 & AEAD128 & AEAD128/v1.2 \\\\"], body,
        ["Potência de \\texttt{report\\_power} (Design Compiler) nas netlists de 100\\,ns, "
         "relógio de 100\\,ns (10\\,MHz), com a atividade SAIF da simulação dessas "
         f"netlists com SDF; biblioteca {LIBRARY}. O SAIF cobre só as janelas ativas de "
         "cada operação, da borda que aceita a inicialização até \\texttt{end\\_tag\\_o}; "
         "a contagem fica suspensa entre operações, de modo que o \\textit{reset} que o "
         "\\textit{testbench} legado aplica entre vetores não entra na medida e as "
         "janelas dos dois núcleos são equivalentes. $E_{op} = P \\times "
         "T_{janelas}/800$ e $E_{bit} = P \\times T_{janelas}/N_{bits}$, com "
         f"$N_{{bits}}$ = {num(lat_a['pt_bits'], 0)} (PT) ou "
         f"{num(lat_a['adpt_bits'], 0)} (AD+PT). Conflitos PWR-19: objetos da mesma "
         "\\textit{net} hierárquica com atividades diferentes no SAIF; o DC usa a maior "
         "taxa, o que torna a estimativa conservadora. A 10\\,MHz, no canto "
         "ss/125\\,$^\\circ$C, a fuga domina; a energia dinâmica por operação "
         "praticamente não depende da frequência, enquanto a parcela de fuga escala "
         "com o tempo de execução."]))

    # verificação
    fma, fmb = A["fm"], B["fm"]
    ga, gb = A["gls"], B["gls"]
    body = [
        ["Formality: pontos de comparação aprovados", num(int(fma["passing_points"]), 0),
         num(int(fmb["passing_points"]), 0)],
        ["Formality: pontos falhos", fma["failing_points"], fmb["failing_points"]],
        ["Formality: pontos não verificados", fma["unverified_points"],
         fmb["unverified_points"]],
        ["Formality: pontos abortados", fma.get("aborted_points", "---"),
         fmb.get("aborted_points", "---")],
        "\\midrule",
        ["GLS com SDF: operações aprovadas",
         f"{ga['passed']}/{ga['passed'] + ga['failed']}",
         f"{gb['passed']}/{gb['passed'] + gb['failed']}"],
        ["GLS: violações de temporização", str(ga["timing_violations"]),
         str(gb["timing_violations"])],
        ["SAIF: \\textit{nets} anotadas (\\%)", num(pa["nets_annotated_pct"], 2),
         num(pb["nets_annotated_pct"], 2)],
        ["SAIF: \\textit{nets} do projeto", num(pa["nets_total"], 0),
         num(pb["nets_total"], 0)],
        ["SAIF: conflitos de atividade (PWR-19)", num(pa["saif_conflicts"], 0),
         num(pb["saif_conflicts"], 0)],
    ]
    (tab_dir / "tab_verificacao.tex").write_text(table(
        "tab:verificacao", "Verificação pós-síntese", "lrr",
        ["Verificação & v1.2 & AEAD128 \\\\"], body,
        ["Equivalência formal entre o RTL (\\texttt{src/includes.sv}) e a netlist de "
         "100\\,ns com o SVF do Design Compiler. GLS: v1.2 com os 800 vetores "
         "legados; AEAD128 com as 800 operações do conjunto comum, ciphertext e tag "
         "comparados com a referência em C; anotação SDF no canto ss."]))

    # --- dados pgfplots ------------------------------------------------------
    for top in TOPS:
        d = data[top]
        pts = {}
        for p in d["fmax_points"]:
            per = float(p["period_ns"])
            pts[per] = (float(p["cell_area"]), float(p["wns_ns"]),
                        1 if p["result"] == "met" else 0)
        for scen in ("dc_100ns", "dc_20ns"):
            s = d[scen]
            pts.setdefault(s["period_ns"], (s["cell_area"], s["wns_ns"],
                                            1 if s["wns_ns"] >= 0 else 0))
        lines = ["% Área x período (" + NAME[top] + "): pontos da busca de fmax "
                 "e execuções DC de 100 e 20 ns; atende = 1 se WNS >= 0",
                 "periodo_ns freq_mhz area_um2 area_kge wns_ns atende"]
        for per in sorted(pts):
            area, wns, ok = pts[per]
            lines.append(f"{per:g} {1000 / per:.4f} {area:.4f} {area / GE_UM2 / 1000:.4f} "
                         f"{wns:.6g} {ok}")
        (tab_dir / f"area_periodo_{top}.dat").write_text("\n".join(lines) + "\n")

    lines = ["% Latência total (ciclos) por operação do conjunto comum",
             "ad_bytes pt_bytes v12_total aead128_total"]
    legacy_total = "v12e_total" if args.gls_ascon_comum else "v12_total"
    lines += [f"{r['ad_bytes']} {r['pt_bytes']} {r[legacy_total]} {r['aead128_total']}"
              for r in lat_rows]
    (tab_dir / "latencia_comum.dat").write_text("\n".join(lines) + "\n")

    for axis, other in (("pt", "ad"), ("ad", "pt")):
        groups = {}
        for r in lat_rows:
            groups.setdefault(int(r[f"{axis}_bytes"]), []).append(r)
        lines = [f"% Latência total (ciclos) por comprimento de {axis.upper()} no conjunto "
                 f"comum (mín./média/máx. sobre o {other.upper()})",
                 f"{axis}_bytes n v12_min v12_med v12_max aead128_min aead128_med "
                 "aead128_max"]
        for length in sorted(groups):
            g = groups[length]
            cells = [str(length), str(len(g))]
            for p in ("v12", "aead128"):
                vals = [int(r[f"{p}_total"]) for r in g]
                cells += [str(min(vals)), f"{sum(vals) / len(vals):.3f}", str(max(vals))]
            lines.append(" ".join(cells))
        (tab_dir / f"latencia_por_{axis}.dat").write_text("\n".join(lines) + "\n")

    grid = {(int(r["ad_bytes"]), int(r["pt_bytes"])): int(r["aead128_total"])
            for r in grid_rows}
    ads = sorted({a for a, _ in grid})
    pts_ = sorted({p for _, p in grid})
    lines = ["% Grade AEAD128: latência total (ciclos); linhas em branco separam os "
             "valores de AD (formato de malha do pgfplots)", "ad_bytes pt_bytes total"]
    for a in ads:
        lines += [f"{a} {p} {grid[(a, p)]}" for p in pts_]
        lines.append("")
    (tab_dir / "latencia_grade_aead128.dat").write_text("\n".join(lines))
    sel = [a for a in (0, 16, 32, 64) if a in ads]
    lines = ["% AEAD128: latência total (ciclos) x PT para AD fixo (grade)",
             "pt_bytes " + " ".join(f"ad{a}" for a in sel)]
    lines += [f"{p} " + " ".join(str(grid[(a, p)]) for a in sel) for p in pts_]
    (tab_dir / "latencia_aead128_pt.dat").write_text("\n".join(lines) + "\n")

    # --- fontes ----------------------------------------------------------------
    seen = {}
    for path, digest in SOURCES:
        seen[path] = digest
    with open(out_dir / "ppa_fontes.tsv", "w") as fh:
        fh.write("arquivo\tsha256\n")
        for path in sorted(seen):
            fh.write(f"{path}\t{seen[path]}\n")

    # --- resumo ----------------------------------------------------------------
    for top in TOPS:
        d = data[top]
        s, f, p, e = d["dc_100ns"], d["fmax"], d["power"], d["energy"]
        print(f"[PPA] {top}: área 100 ns {s['cell_area']:.1f} µm² ({s['area_ge']:.0f} GE), "
              f"20 ns {d['dc_20ns']['cell_area']:.1f}, fmax {f['cell_area']:.1f}; "
              f"fmax {f['freq_mhz']:.2f} MHz; P {p['total_uw']:.2f} µW; "
              f"E/op {e['gls_op_total']:.1f} pJ (GLS)")
    print(f"[PPA] Saída: {rel(out_dir)}/ppa.csv e {rel(tab_dir)}/")
    print("[PPA] PASS")


if __name__ == "__main__":
    main()
