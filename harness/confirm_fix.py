"""Root-cause confirmation: run the patched core (Bfix = B + F1,F2,F3) against the golden model.
usage: confirm_fix.py <seed0> <count> [--nobias] [--x0]  |  confirm_fix.py --directed"""
import os, sys, json
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, HERE)
import run_cosim as rc, gen_prog

def one(prog, tag):
    return rc.diff(rc.sim("Bfix", prog, tag), rc.spec_state(prog))

if __name__ == "__main__":
    if sys.argv[1] == "--directed":
        import directed
        for name, p in directed.T.items():
            d = one(p, "fx_" + name)
            print(f"{name:16s} Bfix==gold {str(not d):6s} {d[:3]}")
        sys.exit(0)
    s0, cnt = int(sys.argv[1]), int(sys.argv[2])
    bias, x0 = "--nobias" not in sys.argv, "--x0" in sys.argv
    sfx = ("" if bias else "_nobias") + ("_x0" if x0 else "")
    bad = []
    for s in range(s0, s0 + cnt):
        d = one(gen_prog.gen(s, hazard_bias=bias, allow_x0_dest=x0), f"fx{s}")
        if d: bad.append({"seed": s, "Bfix_vs_gold": d[:6]})
    print(json.dumps({"n": cnt, "Bfix_ok": cnt - len(bad), "bad_seeds": [b["seed"] for b in bad][:50]}))
    json.dump(bad, open(os.path.join(ROOT, "results", f"fix_{s0}_{cnt}{sfx}.json"), "w"), indent=1)
