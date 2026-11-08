#!/bin/bash
# usage: run_formT.sh <template> <A|B> [solver]   env: DEFS (-DNEG negative control), BSRC (alt. B sources), TAG, TMO
D="$(cd "$(dirname "$0")/.." && pwd)"; T=$1; C=$2; S=${3:-z3}; O=$D/build/formT_${T}_${C}${DEFS// /}${TAG}
mkdir -p $D/build; ulimit -v 9000000
case "$T$C" in
  LUA) N=55;; LUB) N=144;;
  X0A) N=46;; X0B) N=120;;
  RFA) N=55;; RFB) N=144;;
  ALUA) N=40;; ALUB) N=104;;
  BRA) N=58;; BRB) N=152;;
esac
# A is single-edge: async2sync/dffunmap is exact. B also uses negedge flops: clk2fflogic models both edges exactly.
if [ "$C" = A ]; then SRC="$D/ultraembedded_riscv/core/riscv/*.v"; INC=$D/ultraembedded_riscv/core/riscv; CLK="async2sync; dffunmap"
else INC=${BSRC:-$D/jasonlin_cpu/src}; SRC=$INC/CPU.v; CLK="clk2fflogic"; fi
yosys -q -p "read_verilog -formal $DEFS -I $INC $SRC $D/formal/formT_${T}_${C}.v; prep -top formT_${T}_${C}; flatten; $CLK; opt_clean; write_smt2 -wires $O.smt2" 2>&1 | grep -v "^$" | grep -v "Replacing memory" | head -3
timeout ${TMO:-1800} yosys-smtbmc -s $S -t $N --dump-vcd $O.vcd $O.smt2 2>&1 | tr '\r' '\n' | grep -E 'Status|Assert failed|rror' | tail -3
