"""Directed divergence probes (each isolates one hypothesis). Prints gold vs A vs B for the destination regs."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import run_cosim as rc
from rv_model import *
N = lambda k: [NOP] * k
TAIL = [ADDI(5, 0, 7), ADDI(6, 0, 8), ADDI(7, 0, 9)] + N(10)
T = {}
# branch condition: equal vs not-equal, operands settled (no RAW near the branch)
T["BR_NE_settled"]  = [ADDI(1, 0, 1)] + N(5) + [BEQ(1, 0, 12)] + TAIL            # not taken -> x5,x6,x7 all written
T["BR_EQ_settled"]  = [ADDI(1, 0, 1), ADDI(2, 0, 1)] + N(5) + [BEQ(1, 2, 12)] + TAIL  # taken -> skip x5,x6
# RAW into the branch at distance 1,2,3 (producer = ALU op)
for d in (1, 2, 3):
    T[f"BR_EQ_raw_d{d}"] = [ADDI(2, 0, 1)] + N(5) + [ADDI(1, 0, 1)] + N(d - 1) + [BEQ(1, 2, 12)] + TAIL
    T[f"BR_NE_raw_d{d}"] = [ADDI(2, 0, 1)] + N(5) + [ADDI(1, 0, 5)] + N(d - 1) + [BEQ(1, 2, 12)] + TAIL
# load into branch
T["BR_EQ_lw_d1"] = [SW(0, 0, 0)] + N(5) + [LW(1, 0, 0), BEQ(1, 0, 12)] + TAIL
T["BR_EQ_lw_d2"] = [SW(0, 0, 0)] + N(5) + [LW(1, 0, 0), NOP, BEQ(1, 0, 12)] + TAIL
# BEQ directly after an independent lw: B's (miswired) hazard unit stalls, IF/ID then corrupts pc/pcIm (D5+D6)
T["BR_EQ_after_lw_indep"] = [ADDI(1, 0, 1), ADDI(2, 0, 1)] + N(5) + [LW(9, 0, 0), BEQ(1, 2, 12)] + TAIL
T["BR_NE_after_lw_indep"] = [ADDI(1, 0, 1)] + N(5) + [LW(9, 0, 0), BEQ(1, 0, 12)] + TAIL
# plain data hazards (no branch): forwarding paths and load-use
T["RAW_d1"] = [ADDI(1, 0, 3), ADD(2, 1, 1), ADD(3, 2, 2)] + N(8)
T["LOAD_USE"] = [ADDI(1, 0, 9), SW(1, 0, 4), LW(2, 0, 4), ADD(3, 2, 2)] + N(8)
T["LOAD_USE_sw"] = [ADDI(1, 0, 9), SW(1, 0, 4), LW(2, 0, 4), SW(2, 0, 8)] + N(8)
# spec-level corner: write to x0 must be discarded
T["X0_WRITE"] = [ADDI(0, 0, 5), ADD(1, 0, 0)] + N(8)
# unsupported-by-B reserved loader byte
T["LOADER_FF_BYTE"] = [ADDI(1, 0, -1)] + N(8)
if __name__ == "__main__":
    print(f"{'test':16s} A==gold  B==gold   details(B vs gold)")
    for name, p in T.items():
        r = rc.check(p, "d_" + name)
        print(f"{name:16s} {str(not r['A_vs_gold']):8s} {str(not r['B_vs_gold']):8s} {r['B_vs_gold'][:4]}")
