#!/bin/bash
# parse + elaborate every generated template for both cores
D="$(cd "$(dirname "$0")/.." && pwd)"
python3 $D/formal/gen_templates.py
for f in $D/formal/formT_*_[AB].v; do
  m=$(basename $f .v); c=${m: -1}
  if [ "$c" = A ]; then S="$D/ultraembedded_riscv/core/riscv/*.v"; I=$D/ultraembedded_riscv/core/riscv; else S=$D/jasonlin_cpu/src/CPU.v; I=$D/jasonlin_cpu/src; fi
  r=$(yosys -q -p "read_verilog -formal -I $I $S $f; prep -top $m" 2>&1 | grep -i "error" | head -3)
  echo "$m: ${r:-OK}"
done
