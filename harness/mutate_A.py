"""Mutation analysis of the verification flow: inject single source-level bugs into copies of DUT-A and check
whether the methodology (simulation against the golden model + the formal templates) detects them.

Mutants are made on copies in build/mutants/ (upstream sources are never touched). Each mutant changes exactly
one operator or constant on one line, using classic mutation operators:
  AOR  ' + ' <-> ' - '        ROR  '==' <-> '!='        LCR  '&&' <-> '||'
  BOR  ' & ' <-> ' | '        UOI  drop a leading '!' or '~'      CST  1'b0 <-> 1'b1

usage:
  mutate_A.py --list                    enumerate mutation sites (no runs)
  mutate_A.py <n> [workers]             sample n mutants (fixed seed), run all checks -> results/mutation.json/.txt
  mutate_A.py <n> [workers] --only 3,17 re-run only these mutant ids of the same sample (results not saved)
"""
import os, re, sys, json, random, shutil, subprocess
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, HERE)
# The shell runners are not safe for paths containing spaces. Prefer the logical working directory (e.g. a
# space-free symlink such as ~/formal) over the physical path, and refuse to run on a path with spaces.
if os.path.isfile(os.path.join(os.environ.get("PWD", ""), "formal", "run_abc.sh")):
    ROOT = os.environ["PWD"]; HERE = os.path.join(ROOT, "harness")
if " " in ROOT:
    sys.exit(f"mutate_A.py: project path contains a space ({ROOT}); run it from a space-free path or symlink")
SRC = os.path.join(ROOT, "ultraembedded_riscv", "core", "riscv")
MUT = os.path.join(ROOT, "build", "mutants")
FILES = ["riscv_alu.v", "riscv_exec.v", "riscv_issue.v", "riscv_lsu.v", "riscv_multiplier.v", "riscv_regfile.v",
         "riscv_decode.v", "riscv_decoder.v", "riscv_fetch.v", "riscv_pipe_ctrl.v"]
SEED = 2026

OPS = [  # (name, regex matching the original text, replacement)
    ("AOR+-", r" \+ ", " - "), ("AOR-+", r" - ", " + "),
    ("ROR==", r"==", "!="), ("ROR!=", r"!=", "=="),
    ("LCR&&", r"&&", "||"), ("LCR||", r"\|\|", "&&"),
    ("BOR&|", r"(?<![&|]) & (?![&|])", " | "), ("BOR|&", r"(?<![&|]) \| (?![&|])", " & "),
    ("UOI!", r"!(?=[A-Za-z_(])", ""), ("UOI~", r"~(?=[A-Za-z_(])", ""),
    ("CST01", r"1'b0", "1'b1"), ("CST10", r"1'b1", "1'b0"),
]
SKIP = re.compile(r"^\s*(`|input\b|output\b|parameter\b|localparam\b|module\b|,\s*(input|output)\b|reg\b[^=]*;\s*$|wire\b[^=]*;\s*$)")

# formal templates used for detection (DUT-A only): (job, top, defines, depth in cycles)
FORMAL = [("alu_sym_regs", "formR_A", "-DNOMUL", 34), ("mul_integration", "formR_A", "-DSMALLOPS", 34),
          ("branch", "formBR_A", "", 42), ("loadstore", "formT_LU_A", "", 55), ("x0", "formT_X0_A", "", 46),
          ("regfile", "formT_RF_A", "", 55)]
SIM_RANDOM = [(s, True) for s in range(200)] + [(10000 + s, False) for s in range(100)]  # 200 biased + 100 unbiased


def code_part(line):
    i = line.find("//")
    return line if i < 0 else line[:i]


def sites():
    out = []
    for f in FILES:
        for ln, line in enumerate(open(os.path.join(SRC, f)).read().split("\n"), 1):
            code = code_part(line)
            if not code.strip() or SKIP.match(code):
                continue
            for name, rx, rep in OPS:
                for m in re.finditer(rx, code):
                    out.append({"file": f, "line": ln, "op": name, "col": m.start(), "len": m.end() - m.start(),
                                "rep": rep, "orig": line.strip()})
    return out


def make(mid, site):
    d = os.path.join(MUT, f"m{mid:03d}")
    if os.path.exists(d):
        shutil.rmtree(d)
    shutil.copytree(SRC, d)
    if site is None:                          # m000: unmutated copy (sanity: must never be detected)
        return d, ""
    p = os.path.join(d, site["file"])
    lines = open(p, newline="").read().split("\n")
    L = lines[site["line"] - 1]
    lines[site["line"] - 1] = L[:site["col"]] + site["rep"] + L[site["col"] + site["len"]:]
    open(p, "w", newline="").write("\n".join(lines))
    return d, lines[site["line"] - 1].strip()


def run_one(arg):
    mid, site = arg
    import run_cosim as rc, gen_prog, directed
    d, mutated = make(mid, site)
    name = f"Amut{mid:03d}"
    r = {"id": mid, "site": site, "mutated": mutated}
    # compile the simulator
    exe = os.path.join(ROOT, "build", "sim" + name)
    cp = subprocess.run(["iverilog", "-g2005", "-I", d, "-o", exe, os.path.join(HERE, "tb_A.v")] +
                        [os.path.join(d, f) for f in sorted(os.listdir(d)) if f.endswith(".v")],
                        capture_output=True, text=True)
    if cp.returncode != 0:
        r["status"] = "stillborn"; r["error"] = cp.stderr.strip().splitlines()[:2]
        return r
    # simulation: directed probes, then random programs; stop at the first mismatch
    r["sim"] = None
    for tname, prog in list(directed.T.items()) + [(f"rand{s}{'' if b else 'u'}", gen_prog.gen(s, hazard_bias=b))
                                                    for s, b in SIM_RANDOM]:
        try:
            dd = rc.diff(rc.sim(name, prog, f"{name}_{tname}"), rc.spec_state(prog))
        except Exception as e:                # hang/timeout/unparsable dump counts as detection
            dd = [f"sim error: {type(e).__name__}"]
        if dd:
            r["sim"] = {"test": tname, "diff": dd[:3]}
            break
    # formal templates (run all, to see which ones catch the mutant)
    r["formal"] = {}
    for job, top, defs, depth in FORMAL:
        env = dict(os.environ, ASRC=d, DEFS=defs, TAG=f"_{name}_{job}", TMO="900")
        pr = subprocess.run(["bash", os.path.join(ROOT, "formal", "run_abc.sh"), top, "A", str(depth)],
                            env=env, capture_output=True, text=True)
        out = pr.stdout
        st = (re.findall(r"Status: (\S+)", out) or ["UNKNOWN"])[-1]
        r["formal"][job] = {"PASSED": "pass", "FAILED": "DETECTED"}.get(st, "unknown")
        if r["formal"][job] == "unknown":
            r.setdefault("formal_raw", {})[job] = (out + pr.stderr)[-600:]
    r["formal_detected"] = any(v == "DETECTED" for v in r["formal"].values())
    r["sim_detected"] = r["sim"] is not None
    r["status"] = "killed" if (r["formal_detected"] or r["sim_detected"]) else "survived"
    # keep the disk tidy: the mutant copy is reproducible from its site description
    shutil.rmtree(d, ignore_errors=True)
    for f in os.listdir(os.path.join(ROOT, "build")):
        if name in f:
            try: os.remove(os.path.join(ROOT, "build", f))
            except OSError: pass
    return r


def report(res):
    alive = [r for r in res if r["id"] != 0 and r["status"] != "stillborn"]
    killed = [r for r in alive if r["status"] == "killed"]
    lines = ["# Mutation analysis of the verification flow (DUT-A)", ""]
    s0 = next((r for r in res if r["id"] == 0), None)
    lines.append(f"sanity (unmutated copy m000): {s0['status'] if s0 else 'missing'}  (must be 'survived')")
    lines.append(f"mutants: {len(res) - 1}, stillborn (do not compile): {sum(r['status'] == 'stillborn' for r in res)}, "
                 f"valid: {len(alive)}")
    lines.append(f"killed: {len(killed)}/{len(alive)} ({100.0 * len(killed) / max(1, len(alive)):.1f}%)")
    lines.append(f"  by simulation: {sum(r['sim_detected'] for r in alive)}   by formal: "
                 f"{sum(r['formal_detected'] for r in alive)}   by both: "
                 f"{sum(r['sim_detected'] and r['formal_detected'] for r in alive)}   "
                 f"formal only: {sum(r['formal_detected'] and not r['sim_detected'] for r in alive)}   "
                 f"simulation only: {sum(r['sim_detected'] and not r['formal_detected'] for r in alive)}")
    for job, *_ in FORMAL:
        lines.append(f"  formal template {job:16s} kills {sum(r['formal'][job] == 'DETECTED' for r in alive)}"
                     f"  (unknown/timeout {sum(r['formal'][job] == 'unknown' for r in alive)})")
    lines += ["", "## Survivors (to be classified by inspection)", ""]
    for r in alive:
        if r["status"] == "survived":
            s = r["site"]
            lines.append(f"m{r['id']:03d} {s['file']}:{s['line']} {s['op']}: `{s['orig']}`  ->  `{r['mutated']}`")
    return "\n".join(lines)


if __name__ == "__main__":
    allsites = sites()
    if sys.argv[1] == "--list":
        from collections import Counter
        print(len(allsites), "sites;", dict(Counter(s["file"] for s in allsites)))
        print(dict(Counter(s["op"] for s in allsites)))
        sys.exit(0)
    n = int(sys.argv[1]); workers = int(sys.argv[2]) if len(sys.argv) > 2 else 8
    chosen = random.Random(SEED).sample(allsites, n)
    jobs = [(0, None)] + [(i + 1, s) for i, s in enumerate(chosen)]
    only = None
    if "--only" in sys.argv:
        only = {int(x) for x in sys.argv[sys.argv.index("--only") + 1].split(",")}
        jobs = [j for j in jobs if j[0] in only]
    os.makedirs(MUT, exist_ok=True)
    with Pool(workers) as p:
        res = sorted(p.map(run_one, jobs, chunksize=1), key=lambda r: r["id"])
    if only is not None:
        for r in res:
            print(f"m{r['id']:03d} {r['status']:9s} sim={r.get('sim_detected')} formal={r.get('formal')}")
        sys.exit(0)
    json.dump(res, open(os.path.join(ROOT, "results", "mutation.json"), "w"), indent=1)
    txt = report(res)
    open(os.path.join(ROOT, "results", "mutation.txt"), "w").write(txt + "\n")
    print(txt)
