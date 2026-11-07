"""L1 driver: run golden, A, B on programs; compare final state. Usage: run_cosim.py <seed0> <count> [--nobias] [--x0]"""
import os, subprocess, sys, json, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "golden")); sys.path.insert(0, HERE)
from rv_model import run, DMEM_BYTES
import gen_prog

TMP = os.path.join(ROOT, "build", "tmp"); os.makedirs(TMP, exist_ok=True)


XVAL = -1  # a dumped value containing X/Z bits: never equal to a defined 32-bit value


def val(tok):
    return XVAL if any(c in tok.lower() for c in "xz") else int(tok, 16)


def parse(path):
    regs, mem = [0] * 32, [0] * 8
    for l in open(path):
        t = l.split()
        if t[0] == "r": regs[int(t[1])] = val(t[2])
        elif t[0] == "m": mem[int(t[1])] = val(t[2])
    return regs, mem


def sim(which, prog, tag):
    hexf = os.path.join(TMP, f"{tag}.hex"); out = os.path.join(TMP, f"{tag}_{which}.out")
    open(hexf, "w").write("\n".join("%08x" % w for w in prog) + "\n")
    args = ["vvp", "-n", os.path.join(ROOT, "build", "sim" + which), f"+prog={hexf}", f"+out={out}"]
    if which.startswith("B"): args.append(f"+nwords={len(prog)}")
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
    return parse(out)


def spec_state(prog):
    regs, mem = run(prog)
    return regs, [int.from_bytes(mem[4 * i:4 * i + 4], "little") for i in range(8)]


def fmt(v):
    return "xxxxxxxx" if v == XVAL else f"{v:08x}"


def diff(s1, s2):
    d = []
    for i in range(32):
        if s1[0][i] != s2[0][i]: d.append(f"x{i}:{fmt(s1[0][i])}!={fmt(s2[0][i])}")
    for i in range(8):
        if s1[1][i] != s2[1][i]: d.append(f"m{i}:{fmt(s1[1][i])}!={fmt(s2[1][i])}")
    return d


def check(prog, tag):
    g = spec_state(prog)
    a = sim("A", prog, tag); b = sim("B", prog, tag)
    return {"A_vs_gold": diff(a, g), "B_vs_gold": diff(b, g), "A_vs_B": diff(a, b)}


if __name__ == "__main__":
    s0, cnt = int(sys.argv[1]), int(sys.argv[2])
    bias = "--nobias" not in sys.argv
    x0 = "--x0" in sys.argv
    sfx = ("" if bias else "_nobias") + ("_x0" if x0 else "")
    stats = {"n": 0, "A_ok": 0, "B_ok": 0, "AB_eq": 0}; fails = []
    for s in range(s0, s0 + cnt):
        prog = gen_prog.gen(s, hazard_bias=bias, allow_x0_dest=x0)
        r = check(prog, f"s{s}")
        stats["n"] += 1; stats["A_ok"] += not r["A_vs_gold"]; stats["B_ok"] += not r["B_vs_gold"]; stats["AB_eq"] += not r["A_vs_B"]
        if r["A_vs_gold"] or r["B_vs_gold"]: fails.append({"seed": s, **{k: v[:6] for k, v in r.items()}})
    print(json.dumps(stats))
    json.dump(fails, open(os.path.join(ROOT, "results", f"cosim_{s0}_{cnt}{sfx}.json"), "w"), indent=1)
