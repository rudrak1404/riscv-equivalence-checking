"""Replay a program (list of hex words or a named formal CEX) in simulation on gold, A, B, Bfix.
usage: replay.py <hex> <hex> ...  |  replay.py --brcex <i1> <i2> <gap>  [--pad N leading nops]"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import run_cosim as rc
from rv_model import *
import rvdis as D

def brcex(i1, i2, gap, pad=0):
    return [NOP] * pad + [ADDI(1, 0, i1), ADDI(2, 0, i2)] + [NOP] * gap + \
           [BEQ(1, 2, 12), ADDI(5, 0, 7), ADDI(6, 0, 8), ADD(7, 5, 6), SW(7, 0, 0)] + [NOP] * 10

if __name__ == "__main__":
    a = sys.argv[1:]
    pad = 0
    if "--pad" in a: k = a.index("--pad"); pad = int(a[k + 1]); del a[k:k + 2]
    if a[0] == "--brcex": prog = brcex(int(a[1], 0), int(a[2], 0), int(a[3]), pad)
    else: prog = [int(x, 16) for x in a]
    for k, w in enumerate(prog):
        if w != NOP: print(f"  {k:2d} {w:08x} {D.dis(w)}")
    g = rc.spec_state(prog)
    for c in ("A", "B", "Bfix"):
        s = rc.sim(c, prog, "replay")
        print(f"{c:5s} mem0={s[1][0]:08x} gold={g[1][0]:08x}  diff={rc.diff(s, g)[:4]}")
