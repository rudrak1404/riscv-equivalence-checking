"""Root-cause attribution: for every program on which B diverges from the golden model, find which fix set
makes it correct.  Variants (built by build.sh): Bfix_F1, Bfix_F2, Bfix_F2F3, Bfix_F2F3F4, Bfix (= F1..F4).

Classification (first match wins):
  D1 only        -> fixed by F1 alone
  D2 only        -> fixed by F2 alone
  D2+D3          -> needs F2+F3
  D2+D3+D6       -> needs F2+F3+F4
  needs D1 + ... -> only the full fix set works (x0 writes combined with branch bugs)
  UNEXPLAINED    -> even the full fix set fails  (must be 0 for the catalogue to be complete)

usage: attribute.py  [workers]   -> results/attribution.json + printed table
"""
import os, sys, json, glob
from multiprocessing import Pool
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, HERE)
import run_cosim as rc, gen_prog

VARIANTS = ["Bfix_F1", "Bfix_F2", "Bfix_F2F3", "Bfix_F2F3F4", "Bfix"]
LABEL = {"Bfix_F1": "D1 only", "Bfix_F2": "D2 only", "Bfix_F2F3": "D2+D3", "Bfix_F2F3F4": "D2+D3+D6",
         "Bfix": "D1 + branch bugs"}


def failing_programs():
    """(campaign, seed, bias, x0) for every B failure recorded by run_cosim.py campaigns."""
    out = []
    for f in sorted(glob.glob(os.path.join(ROOT, "results", "cosim_*.json"))):
        name = os.path.basename(f)
        bias, x0 = "_nobias" not in name, "_x0" in name
        camp = "x0" if x0 else ("nobias" if not bias else "biased")
        for x in json.load(open(f)):
            if x["B_vs_gold"]:
                out.append((camp, x["seed"], bias, x0))
    return out


def classify(item):
    camp, seed, bias, x0 = item
    prog = gen_prog.gen(seed, hazard_bias=bias, allow_x0_dest=x0)
    gold = rc.spec_state(prog)
    ok = {}
    for v in VARIANTS:
        ok[v] = not rc.diff(rc.sim(v, prog, f"at_{camp}_{seed}"), gold)
    label = next((LABEL[v] for v in VARIANTS if ok[v]), "UNEXPLAINED")
    return {"campaign": camp, "seed": seed, "class": label, "ok": ok}


if __name__ == "__main__":
    workers = int(sys.argv[1]) if len(sys.argv) > 1 else 6
    items = failing_programs()
    with Pool(workers) as p:
        res = p.map(classify, items, chunksize=4)
    json.dump(res, open(os.path.join(ROOT, "results", "attribution.json"), "w"), indent=1)
    from collections import Counter
    tab = Counter((r["campaign"], r["class"]) for r in res)
    camps = sorted({r["campaign"] for r in res})
    classes = list(LABEL.values()) + ["UNEXPLAINED"]
    print(f"{'class':20s}" + "".join(f"{c:>10s}" for c in camps) + f"{'total':>10s}")
    for k in classes:
        row = [tab[(c, k)] for c in camps]
        print(f"{k:20s}" + "".join(f"{n:>10d}" for n in row) + f"{sum(row):>10d}")
    print(f"{'failing programs':20s}" + "".join(f"{sum(tab[(c, k)] for k in classes):>10d}" for c in camps) + f"{len(res):>10d}")
