#!/bin/bash
# MUL equivalence for all 32-bit operands. usage: run_mul.sh [solver]   env: DEFS (-DNEG), TAG, TMO
# Preparation (formal/mul_prep.ys) uses only equivalence-preserving yosys rewrites (opt, wreduce): with the
# opcode fixed to MUL, A's 65-bit product is narrowed to its low 32 bits, exactly what the ISA observes.
D="$(cd "$(dirname "$0")/.." && pwd)"; S=${1:-z3}; O=$D/build/mul_eq${TAG}
mkdir -p $D/build; ulimit -v 9000000; cd $D
sed "s#{DEFS}#$DEFS#" formal/mul_prep.ys > $O.ys
yosys -q -s $O.ys -p "write_smt2 -wires $O.smt2" 2>&1 | grep -v "^$" | head -3
timeout ${TMO:-1800} yosys-smtbmc -s $S -t 4 --dump-vcd $O.vcd $O.smt2 2>&1 | tr '\r' '\n' | grep -E 'Status|Assert failed|rror' | tail -3
