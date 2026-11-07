"""Why B passes its own vendor test: the shipped loop (jasonlin_cpu/dat/instruction2.txt, vendor ops removed)
hides D2 because an unconditional back-branch sits in the delay slot of the exit BEQ. One extra NOP exposes it."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import run_cosim as rc, rvdis
from rv_model import *
head = [0x00000213, 0x00000413, 0x00100493, 0x00f00513, 0x00000893, 0x00100913, 0x00a22023,
        0x00022803, 0x00080a13, 0x40980833, 0x012888b3, 0x00090993, 0x00088913, 0x00098893]   # vendor pc 0..52
tail = [0x031905b3, 0x02b905b3, 0x00b90633] + [NOP] * 10                                        # mul/mul/add
progs = {
  "vendor loop (as shipped)":                      head + [BEQ(16, 8, 8), BEQ(0, 0, -24)] + tail,
  "same loop, one NOP before the back-branch":     head + [BEQ(16, 8, 12), NOP, BEQ(0, 0, -28)] + tail,
}
for name, p in progs.items():
    g = rc.spec_state(p)
    print(f"== {name}:  ", "; ".join(rvdis.dis(w) for w in p[14:17]))
    for c in ("A", "B", "Bfix"):
        s = rc.sim(c, p, "vl")
        print(f"   {c:5s} x11={s[0][11]:08x} x12={s[0][12]:08x} x16={s[0][16]:08x}   gold x11={g[0][11]:08x} x12={g[0][12]:08x}  match={not rc.diff(s, g)}")
