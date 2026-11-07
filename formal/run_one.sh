#!/bin/bash
# Generic BMC runner for the hand-written wrappers.
# usage: run_one.sh <top> <A|B> <depth> [solver]
#   env: DEFS (verilog defines), TAG (output suffix), BSRC (alternative B source dir), TMO (seconds)
#   A: single-edge design -> async2sync; dffunmap (exact).  depth in cycles.
#   B: negedge register file -> explicit $global_clock + clk2fflogic (exact). depth in half-cycle steps.
D="$(cd "$(dirname "$0")/.." && pwd)"; TOP=$1; C=$2; N=$3; S=${4:-z3}; O=$D/build/${TOP}${TAG}
[ -n "$TOP" ] && [ -n "$C" ] && [ -n "$N" ] || { echo "usage: run_one.sh <top> <A|B> <depth> [solver]"; exit 2; }
mkdir -p $D/build; ulimit -v 9000000
if [ "$C" = A ]; then INC=$D/ultraembedded_riscv/core/riscv; SRC="$INC/*.v"; CLK="async2sync; dffunmap"
else INC=${BSRC:-$D/jasonlin_cpu/src}; SRC=$INC/CPU.v; CLK="clk2fflogic"; fi
yosys -q -p "read_verilog -formal $DEFS -I $INC $SRC $D/formal/$TOP.v; prep -top $TOP; flatten; $CLK; opt_clean; write_smt2 -wires $O.smt2" 2>&1 | grep -v "^$" | grep -v "Replacing memory" | head -3
[ -s $O.smt2 ] || { echo "ERROR: smt2 not generated"; exit 1; }
echo "## run: top=$TOP core=$C depth=$N defs='$DEFS' bsrc='${BSRC:-orig}'"
timeout ${TMO:-3000} yosys-smtbmc -s $S -t $N --dump-vcd $O.vcd $O.smt2 2>&1 | tr '\r' '\n' | grep -E 'Status|Assert failed|rror' | tail -3
