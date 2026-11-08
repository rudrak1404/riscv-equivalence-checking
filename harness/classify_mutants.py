"""Classify the mutants that survived mutate_A.py (results/mutation.json) -> results/mutation_classified.txt

A surviving mutant is only a weakness of the verification if it changes behaviour that the checked space can
observe. Each survivor is put into exactly one class; the reasons were established by reading DUT-A's RTL
(file:line references below). Anything not covered prints as UNCLASSIFIED (must be 0).
"""
import os, re, json, sys
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMMON = {"ADD", "SUB", "AND", "OR", "MUL", "ADDI", "LW", "SW", "BEQ"}

OUTSIDE = "outside ISA_COMMON: only affects instructions that are not checked"
EQUIV = "equivalent mutant: no behavioural change possible"
ENV = "masked by the environment (E3/E6): needs misaligned access, memory stall, invalidate or exception"
ILLEGAL = "illegal-instruction detection only (no illegal instructions in the checked programs)"
NOOBS = "no architectural effect: privilege/CSR/trace/reset state that the checked state does not include"

# decoder.v output ranges (lines): invalid_w 61-121, rd_valid_o 124-166, exec_o 168-188, lsu_o 190-198,
# branch_o 200-207, mul_o 209-213, div_o 215-219, csr_o 221-231
DECODER_RANGES = [((61, 121), ILLEGAL),
                  ((168, 188), EQUIV + " (riscv_decoder exec_o -> issue_exec_w, which is never read; riscv_issue.v:192)"),
                  ((200, 207), EQUIV + " (branch_o -> PCINFO_BRANCH -> pipe_branch_e1_w, never read; riscv_issue.v:212)")]

# individually established reasons: (file, line) -> class
BY_SITE = {
    ("riscv_lsu.v", 162): EQUIV + " (store_inst_w is declared but never used; riscv_lsu.v:160)",
    ("riscv_lsu.v", 171): ENV + " (req_sw_lw_w only feeds the misaligned-address check, riscv_lsu.v:195; E3)",
    ("riscv_lsu.v", 500): EQUIV + " (1-bit FIFO pointer, ADDR_W=1: +1 == -1 mod 2; riscv_lsu.v:349)",
    ("riscv_lsu.v", 303): ENV + " (mem_d_cacheable_o is not used by the memory model)",
    ("riscv_lsu.v", 337): ENV + " (LSU stall/back-pressure; memories always accept, E6)",
    ("riscv_lsu.v", 356): ENV + " (request FIFO push on accept / unaligned split; E3/E6)",
    ("riscv_lsu.v", 399): OUTSIDE + " (byte-load sign extension: LB only)",
    ("riscv_fetch.v", 166): ENV + " (icache invalidate handshake; E6)",
    ("riscv_fetch.v", 198): NOOBS + " (priv_f_q: privilege level never changes, machine mode only)",
    ("riscv_fetch.v", 219): ENV + " (last-fetch-address capture differs only when fetch is stalled; E6)",
    ("riscv_issue.v", 396): ENV + " (pipeline stall from memory latency; E6)",
    ("riscv_issue.v", 415): EQUIV + " (divider ignores non-divide opcodes)",
    ("riscv_multiplier.v", 126): EQUIV + " (operand capture for non-MUL instructions; their product is never written back)",
    ("riscv_pipe_ctrl.v", 169): NOOBS + " (reset value of an empty E1 slot with opcode 0)",
    ("riscv_pipe_ctrl.v", 186): ENV + " (PCINFO_STORE only gates waiting for store completion; 1-cycle memory, E6)",
    ("riscv_pipe_ctrl.v", 375): NOOBS + " (CSR write strobe at reset; CSRs are not part of the checked state)",
    ("riscv_pipe_ctrl.v", 392): NOOBS + " (CSR write strobe on squash; CSRs are not part of the checked state)",
    ("riscv_pipe_ctrl.v", 422): ENV + " (exception squash path; no exceptions in the checked programs)",
    ("riscv_exec.v", 337): OUTSIDE + " (JALR branch-taken flag, inside the INST_JALR case of riscv_exec.v:334)",
    ("riscv_decode.v", 92): EQUIV + " (inside `if (EXTRA_DECODE_STAGE)`, parameter 0: not elaborated)",
    ("riscv_alu.v", 102): OUTSIDE + " (shifter)", ("riscv_alu.v", 138): OUTSIDE + " (shifter)",
    ("riscv_alu.v", 148): OUTSIDE + " (shifter)",
}


def classify(site):
    f, ln = site["file"], site["line"]
    if (f, ln) in BY_SITE:
        return BY_SITE[(f, ln)]
    if f == "riscv_decoder.v":
        for (lo, hi), cls in DECODER_RANGES:
            if lo <= ln <= hi:
                return cls
    toks = set(re.findall(r"`INST_([A-Z0-9]+?)(?:_MASK)?\b", site["orig"]))
    if toks and not (toks & COMMON):
        return OUTSIDE + f" ({', '.join(sorted(toks))})"
    return "UNCLASSIFIED"


if __name__ == "__main__":
    res = json.load(open(os.path.join(ROOT, "results", "mutation.json")))
    valid = [r for r in res if r["id"] != 0 and r["status"] != "stillborn"]
    surv = [r for r in valid if r["status"] == "survived"]
    killed = [r for r in valid if r["status"] == "killed"]
    groups = defaultdict(list)
    for r in surv:
        groups[classify(r["site"]).split(" (")[0]].append((r, classify(r["site"])))
    relevant = len(valid) - sum(len(v) for k, v in groups.items() if k != "UNCLASSIFIED")
    out = ["# Classification of surviving mutants", "",
           f"valid mutants: {len(valid)}; killed: {len(killed)}; survived: {len(surv)}", ""]
    for k in sorted(groups, key=lambda k: -len(groups[k])):
        out.append(f"{len(groups[k]):3d}  {k}")
    unc = len(groups.get("UNCLASSIFIED", []))
    out += ["", f"mutants that can affect the checked space: {len(killed)} killed + {unc} unclassified = {len(killed) + unc}",
            f"mutation score on those: {len(killed)}/{len(killed) + unc}"
            f" ({100.0 * len(killed) / max(1, len(killed) + unc):.1f}%)", "", "## Detail", ""]
    for k in sorted(groups):
        for r, cls in groups[k]:
            s = r["site"]
            out.append(f"m{r['id']:03d} {s['file']}:{s['line']} {s['op']:6s} {cls}")
    print("\n".join(out))
    open(os.path.join(ROOT, "results", "mutation_classified.txt"), "w").write("\n".join(out) + "\n")
