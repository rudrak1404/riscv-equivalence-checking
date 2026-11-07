"""Constrained-random generator of ISA_COMMON programs (E1-E6 in PLAN.md)."""
import random, sys, os
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "golden"))
from rv_model import *

DRAIN = 8  # trailing nops so pipelines drain
RESERVED = (0xFE, 0xFF)  # B's serial loader start/end markers (constraint E7)


def loadable(w):
    return not any(((w >> s) & 0xFF) in RESERVED for s in (0, 8, 16, 24))


class LoadableList(list):
    """Silently drops instructions B's serial loader cannot carry (E7)."""
    def append(self, w):
        if loadable(w): super().append(w)


def gen(seed, hazard_bias=True, allow_x0_dest=False):
    r = random.Random(seed)
    n = r.randint(6, 30)
    pool = list(range(1, r.choice([3, 4, 6, 12])))  # small pool => many RAW hazards
    if not hazard_bias:
        pool = list(range(1, 32))
    prog = LoadableList()
    # seed some registers with small values so BEQ can hit
    for k in pool[: r.randint(1, len(pool))]:
        prog.append(ADDI(k, 0, r.choice([0, 1, 2, 3, 4, -1, 0x7FF, -2048, r.randint(-2048, 2047)])))
    while len(prog) < n:
        t = r.random()
        rd = r.choice(pool)
        if allow_x0_dest and r.random() < 0.05: rd = 0
        a, b = r.choice(pool + [0]), r.choice(pool + [0])
        if t < 0.35:
            prog.append(r.choice([ADD, SUB, AND, OR, MUL])(rd, a, b))
        elif t < 0.55:
            prog.append(ADDI(rd, a, r.choice([0, 1, -1, 4, r.randint(-2048, 2047)])))
        elif t < 0.70:
            prog.append(SW(b, 0, 4 * r.randint(0, 7)))
        elif t < 0.85:
            prog.append(LW(rd, 0, 4 * r.randint(0, 7)))
        else:
            k = r.randint(0, 3)  # skip k instrs forward (target may be inside drain nops)
            prog.append(BEQ(a, b, 4 * (k + 1)))
    prog += [NOP] * DRAIN
    return prog


if __name__ == "__main__":
    seed = int(sys.argv[1])
    for w in gen(seed):
        print("%08x" % w)
