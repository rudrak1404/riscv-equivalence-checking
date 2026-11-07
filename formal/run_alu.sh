#!/bin/bash
# Exhaustive combinational equivalence of the two ALUs on {ADD,SUB,AND,OR} (all 2^64 operand pairs).
# env: DEFS=-DNEG -> deliberately wrong mapping (OR->XOR), must FAIL
D="$(cd "$(dirname "$0")/.." && pwd)"
out=$(yosys -p "read_verilog $DEFS -I $D/ultraembedded_riscv/core/riscv $D/ultraembedded_riscv/core/riscv/riscv_alu.v $D/jasonlin_cpu/src/ALU.v $D/formal/alu_eq.v; hierarchy -top alu_eq; proc; flatten; opt -fast; sat -verify -prove ok 1 -show a -show b -show sel -timeout 300" 2>&1)
echo "$out" | grep -E "Solving problem|no model found|proof did fail|model found" | head -3
echo "$out" | grep -q "no model found: SUCCESS" && echo "##   Status: PASSED (proof)" || echo "##   Status: FAILED"
