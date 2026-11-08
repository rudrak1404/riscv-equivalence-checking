#!/bin/bash
# BMC with ABC's bmc3 on an AIGER export (bit-level engine, as used by SymbiYosys' "abc bmc3").
# usage: run_abc.sh <top> <A|B|M> <depth> [engine]    engine: bmc3 (default) | pdr (unbounded)
#   <A|B|M>: core A, core B, or M = miter with both cores in one wrapper
#   env: DEFS, TAG, TMO; ASRC / BSRC = alternative source dirs for A / B (mutants, patched B)
#   A: async2sync/dffunmap (exact, single edge). B and M: $global_clock + clk2fflogic (depth in half-cycles)
D="$(cd "$(dirname "$0")/.." && pwd)"; TOP=$1; C=$2; N=$3; E=${4:-bmc3}; O=$D/build/${TOP}${TAG}_abc
mkdir -p $D/build; ulimit -v 9000000
ADIR=${ASRC:-$D/ultraembedded_riscv/core/riscv}; BDIR=${BSRC:-$D/jasonlin_cpu/src}
case $C in
  A) INC="-I $ADIR"; SRC="$ADIR/*.v"; CLK="async2sync; dffunmap" ;;
  B) INC="-I $BDIR"; SRC="$BDIR/CPU.v"; CLK="clk2fflogic" ;;
  M) INC="-I $ADIR -I $BDIR"; SRC="$ADIR/*.v $BDIR/CPU.v"; CLK="clk2fflogic" ;;
  *) echo "ERROR: core must be A, B or M"; exit 2 ;;
esac
V=$D/formal/$TOP.v
yosys -q -p "read_verilog -formal $DEFS $INC $SRC $V; prep -top $TOP; flatten; $CLK; chformal -assume -early; memory_map; opt -fast; setundef -undriven -anyseq; opt_clean; techmap; opt -fast; dffunmap; abc -g AND -fast; opt_clean; write_aiger -I -B -zinit -map $O.aim $O.aig" 2>&1 | grep -v "^$" | grep -v "Replacing memory" | head -5
[ -s $O.aig ] || { echo "ERROR: aig not generated"; exit 1; }
echo "## run: top=$TOP core=$C depth=$N engine=$E defs='$DEFS' asrc='${ASRC:-orig}' bsrc='${BSRC:-orig}'"
if [ "$E" = pdr ]; then CMD="read_aiger $O.aig; fold; strash; pdr -v; write_cex -a $O.cex"
else CMD="read_aiger $O.aig; fold; strash; bmc3 -F $N -v; write_cex -a $O.cex"; fi
out=$(timeout ${TMO:-3000} yosys-abc -c "$CMD" 2>&1)
echo "$out" | grep -E "Output .* was asserted|No output asserted|Property proved|Invariant|Reached|failed|Time =" | tail -4
if echo "$out" | grep -qE "was asserted in frame|Output [0-9]+ of miter .* was asserted"; then echo "##   Status: FAILED"
elif echo "$out" | grep -qE "Property proved|Invariant F"; then echo "##   Status: PASSED (unbounded)"
elif echo "$out" | grep -qE "No output asserted in [0-9]+ frames"; then echo "##   Status: PASSED (bounded)"
else echo "##   Status: UNKNOWN/TIMEOUT"; fi
