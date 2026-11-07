"""Delta-debug a failing program for core B: replace instructions by NOP while B_vs_gold still differs. Prints minimal program."""
import os, sys, json
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import run_cosim as rc, gen_prog
from rv_model import NOP
import rvdis as D

def fails(prog, which="B", tag="min"):
    g = rc.spec_state(prog); s = rc.sim(which, prog, tag + which)
    return bool(rc.diff(s, g))

def minimize(prog, which="B"):
    prog = list(prog)
    changed = True
    while changed:
        changed = False
        for i in range(len(prog)):
            if prog[i] == NOP: continue
            t = prog[:]; t[i] = NOP
            if fails(t, which): prog = t; changed = True
    # trim trailing NOPs but keep drain
    while len(prog) > 1 and prog[-1] == NOP and prog[-2] == NOP and len(prog) > 8: prog.pop()
    return prog

def show(prog):
    return [(k, D.dis(w)) for k, w in enumerate(prog) if w != NOP]

if __name__ == "__main__":
    out = {}
    for s in map(int, sys.argv[1:]):
        p = gen_prog.gen(s)
        if not fails(p): continue
        m = minimize(p)
        print(s, show(m), "| gold", [ (i,hex(v)) for i,v in enumerate(rc.spec_state(m)[0]) if v], "| B", [(i,hex(v)) for i,v in enumerate(rc.sim("B", m, "chk")[0]) if v])
