"""Simulate the formal LU template (addi xa,i1; sw xa,off; lw xb,off; gap nops; add xd,xb,xb; sw xd,0)
over a parameter grid on gold/A/B/Bfix to locate concrete failing instances."""
import os, sys, itertools
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import run_cosim as rc
from rv_model import *

def lu(i1, ra, rb, rd, offw, gap):
    return [ADDI(ra, 0, i1), SW(ra, 0, 4 * offw), LW(rb, 0, 4 * offw)] + [NOP] * gap + \
           [ADD(rd, rb, rb), SW(rd, 0, 0)] + [NOP] * 10

if __name__ == "__main__":
    bad = {}
    for ra, rb, rd in itertools.product((1, 2, 3), repeat=3):
        for offw in range(1, 8):
            for gap in range(3):
                p = lu(5, ra, rb, rd, offw, gap)
                g = rc.spec_state(p)
                for c in ("A", "B", "Bfix"):
                    if rc.diff(rc.sim(c, p, "sw"), g):
                        bad.setdefault(c, []).append((ra, rb, rd, offw, gap))
    for c in ("A", "B", "Bfix"):
        print(c, len(bad.get(c, [])), "failing of", 27 * 7 * 3, bad.get(c, [])[:12])
