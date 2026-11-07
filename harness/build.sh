#!/bin/bash
# usage: build.sh [A] [B] [Bfix] [Bfix_F2 Bfix_F2F3 ...]   (default: A B Bfix). Fails loudly on any compile error.
D="$(cd "$(dirname "$0")/.." && pwd)"; mkdir -p $D/build
T="${@:-A B Bfix}"
for t in $T; do
  case $t in
    A)    iverilog -g2005 -I $D/ultraembedded_riscv/core/riscv -o $D/build/simA.new $D/harness/tb_A.v $D/ultraembedded_riscv/core/riscv/*.v ;;
    B)    iverilog -g2005 -I $D/jasonlin_cpu/src -o $D/build/simB.new $D/harness/tb_B.v $D/jasonlin_cpu/src/CPU.v ;;
    Bfix) python3 $D/harness/make_fixed_B.py > /dev/null || exit 1
          iverilog -g2005 -I $D/build/jasonlin_fixed -o $D/build/simBfix.new $D/harness/tb_B.v $D/build/jasonlin_fixed/CPU.v ;;
    Bfix_*) # partial-fix variant, e.g. Bfix_F2F3 -> fixes F2 F3
          fx=$(echo ${t#Bfix_} | sed 's/F/ F/g'); dir=$D/build/jasonlin_$t
          python3 $D/harness/make_fixed_B.py --out $dir $fx > /dev/null || exit 1
          iverilog -g2005 -I $dir -o $D/build/sim$t.new $D/harness/tb_B.v $dir/CPU.v ;;
    *) echo "unknown target $t"; exit 1 ;;
  esac
  [ $? -eq 0 ] && [ -s $D/build/sim$t.new ] || { echo "BUILD FAILED: $t"; exit 1; }
  mv -f $D/build/sim$t.new $D/build/sim$t; echo "built sim$t"
done
