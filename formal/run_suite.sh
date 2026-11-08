#!/bin/bash
# Complete formal suite (both cores, patched B, leaf proofs, sanity checks) with automatic expected-vs-actual check.
# Engine: ABC bmc3 on AIGER (fast bit-level BMC); leaf proofs use yosys sat (ALU) and yosys-smtbmc/z3 (MUL).
# Every template asserts at a FIXED cycle and the wrappers have no free inputs other than anyconst symbols, so
# BMC to (at least) that cycle is exhaustive for the template: PASSED (bounded) == proof for that program shape.
#
# usage: run_suite.sh          env: P (parallel jobs, default 8), TMO (per job, default 1800 s; a job line
#        may override it, e.g. TMO=0 = no limit for the slow B/M register-file proofs)
# output: results/suite/<job>.log, results/formal_summary.txt
D="$(cd "$(dirname "$0")/.." && pwd)"; F=$D/formal; R=$D/results/suite; mkdir -p $R
export P=${P:-8} TMO=${TMO:-1800}
FIX=$D/build/jasonlin_fixed
[ -f $FIX/CPU.v ] || python3 $D/harness/make_fixed_B.py > /dev/null || exit 1
# template depths from the generator: A in cycles, B and M (miter) in half-cycles
read DLA DLB DXA DXB DMA DMB DRA DRB < <(python3 $F/gen_templates.py | python3 -c "import sys,ast; d=ast.literal_eval(sys.stdin.read()); print(d['LU'][0], d['LU'][1], d['X0'][0], d['X0'][1], d['ALU'][1], d['BR'][1], d['RF'][0], d['RF'][1])")

# <job> <expected: PASS|FAIL|UNKNOWN> <command...>      (B depths are in half-cycle steps)
# UNKNOWN = full 32-bit MUL inside the whole pipeline: attempted every run, known to exceed TMO (see REPORT.md, section "MUL");
#           MUL is covered by leaf_mul (all 32-bit operands) + *_mul_integration (symbolic regs/op/timing).
cat > $D/build/suite_jobs.txt <<JOBS
leaf_alu                PASS bash $F/run_alu.sh
leaf_alu_NEG            FAIL env DEFS=-DNEG bash $F/run_alu.sh
leaf_mul                PASS env TAG=_wr bash $F/run_mul.sh z3
leaf_mul_NEG            FAIL env DEFS=-DNEG TAG=_wr_neg bash $F/run_mul.sh z3
sanity_anyconst_free    FAIL env DEFS='-DNOMUL -DSANITY_ANYCONST' TAG=_san1 bash $F/run_abc.sh formB B 88
sanity_anyconst_const   PASS env DEFS='-DNOMUL -DSANITY_CONST' TAG=_san2 bash $F/run_abc.sh formB B 88
A_alu_fixed_regs        PASS env DEFS=-DNOMUL bash $F/run_abc.sh formA A 34
A_alu_fixed_regs_NEG    FAIL env DEFS='-DNOMUL -DNEG' TAG=_NEG bash $F/run_abc.sh formA A 34
A_alu_mul_fixed_regs    UNKNOWN env TAG=_MUL bash $F/run_abc.sh formA A 34
A_alu_sym_regs          PASS env DEFS=-DNOMUL bash $F/run_abc.sh formR_A A 34
A_alu_sym_regs_NEG      FAIL env DEFS='-DNOMUL -DNEG' TAG=_NEG bash $F/run_abc.sh formR_A A 34
A_mul_integration       PASS env DEFS=-DSMALLOPS TAG=_SMALL bash $F/run_abc.sh formR_A A 34
A_mul_integration_NEG   FAIL env DEFS='-DSMALLOPS -DNEG' TAG=_SMALL_NEG bash $F/run_abc.sh formR_A A 34
A_alu_mul_sym_regs      UNKNOWN env TAG=_MUL bash $F/run_abc.sh formR_A A 34
A_branch                PASS env TAG=_ALL bash $F/run_abc.sh formBR_A A 42
A_branch_NEG            FAIL env DEFS=-DNEG TAG=_NEG bash $F/run_abc.sh formBR_A A 42
A_loadstore             PASS bash $F/run_abc.sh formT_LU_A A $DLA
A_loadstore_NEG         FAIL env DEFS=-DNEG TAG=_NEG bash $F/run_abc.sh formT_LU_A A $DLA
A_x0                    PASS bash $F/run_abc.sh formT_X0_A A $DXA
A_x0_NEG                FAIL env DEFS=-DNEG TAG=_NEG bash $F/run_abc.sh formT_X0_A A $DXA
B_alu_fixed_regs        PASS env DEFS=-DNOMUL bash $F/run_abc.sh formB B 88
B_alu_fixed_regs_NEG    FAIL env DEFS='-DNOMUL -DNEG' TAG=_NEG bash $F/run_abc.sh formB B 88
B_alu_mul_fixed_regs    UNKNOWN env TAG=_MUL bash $F/run_abc.sh formB B 88
B_alu_sym_regs          PASS env DEFS=-DNOMUL bash $F/run_abc.sh formR_B B 88
B_alu_sym_regs_NEG      FAIL env DEFS='-DNOMUL -DNEG' TAG=_NEG bash $F/run_abc.sh formR_B B 88
B_mul_integration       PASS env DEFS=-DSMALLOPS TAG=_SMALL bash $F/run_abc.sh formR_B B 88
B_mul_integration_NEG   FAIL env DEFS='-DSMALLOPS -DNEG' TAG=_SMALL_NEG bash $F/run_abc.sh formR_B B 88
B_alu_mul_sym_regs      UNKNOWN env TAG=_MUL bash $F/run_abc.sh formR_B B 88
B_branch_all            FAIL env TAG=_ALL bash $F/run_abc.sh formBR_B B 140
B_branch_eq_far         PASS env DEFS=-DEQ_FAR TAG=_EQ_FAR bash $F/run_abc.sh formBR_B B 140
B_branch_eq_far_NEG     FAIL env DEFS='-DEQ_FAR -DNEG' TAG=_EQ_FAR_NEG bash $F/run_abc.sh formBR_B B 140
B_branch_eq_near_D3     FAIL env DEFS=-DEQ_NEAR TAG=_EQ_NEAR bash $F/run_abc.sh formBR_B B 140
B_branch_ne_D2          FAIL env DEFS=-DNE_ONLY TAG=_NE_ONLY bash $F/run_abc.sh formBR_B B 140
B_loadstore             PASS bash $F/run_abc.sh formT_LU_B B $DLB
B_loadstore_NEG         FAIL env DEFS=-DNEG TAG=_NEG bash $F/run_abc.sh formT_LU_B B $DLB
B_x0_D1                 FAIL bash $F/run_abc.sh formT_X0_B B $DXB
Bfix_branch_all         PASS env BSRC=$FIX TAG=_FIXED bash $F/run_abc.sh formBR_B B 140
Bfix_branch_all_NEG     FAIL env BSRC=$FIX DEFS=-DNEG TAG=_FIXED_NEG bash $F/run_abc.sh formBR_B B 140
Bfix_x0                 PASS env BSRC=$FIX TAG=_FIXED bash $F/run_abc.sh formT_X0_B B $DXB
Bfix_x0_NEG             FAIL env BSRC=$FIX DEFS=-DNEG TAG=_FIXED_NEG bash $F/run_abc.sh formT_X0_B B $DXB
Bfix_loadstore          PASS env BSRC=$FIX TAG=_FIXED bash $F/run_abc.sh formT_LU_B B $DLB
Bfix_alu_sym_regs       PASS env BSRC=$FIX DEFS=-DNOMUL TAG=_FIXED bash $F/run_abc.sh formR_B B 88
A_regfile               PASS bash $F/run_abc.sh formT_RF_A A $DRA
A_regfile_NEG           FAIL env DEFS=-DNEG TAG=_NEG bash $F/run_abc.sh formT_RF_A A $DRA
B_regfile               PASS env TMO=0 bash $F/run_abc.sh formT_RF_B B $DRB
B_regfile_NEG           FAIL env DEFS=-DNEG TAG=_NEG bash $F/run_abc.sh formT_RF_B B $DRB
M_regfile               PASS env TMO=0 bash $F/run_abc.sh formT_RF_M M $DRB
M_regfile_NEG           FAIL env DEFS=-DNEG TAG=_NEG bash $F/run_abc.sh formT_RF_M M $DRB
M_alu_sym_regs          PASS env DEFS=-DNOMUL bash $F/run_abc.sh formT_ALU_M M $DMA
M_alu_sym_regs_NEG      FAIL env DEFS='-DNOMUL -DNEG' TAG=_NEG bash $F/run_abc.sh formT_ALU_M M $DMA
M_mul_integration       PASS env DEFS=-DSMALLOPS TAG=_SMALL bash $F/run_abc.sh formT_ALU_M M $DMA
M_mul_integration_NEG   FAIL env DEFS='-DSMALLOPS -DNEG' TAG=_SMALL_NEG bash $F/run_abc.sh formT_ALU_M M $DMA
M_loadstore             PASS bash $F/run_abc.sh formT_LU_M M $DLB
M_loadstore_NEG         FAIL env DEFS=-DNEG TAG=_NEG bash $F/run_abc.sh formT_LU_M M $DLB
M_branch                FAIL bash $F/run_abc.sh formT_BR_M M $DMB
M_x0                    FAIL bash $F/run_abc.sh formT_X0_M M $DXB
Mfix_branch             PASS env BSRC=$FIX TAG=_FIXED bash $F/run_abc.sh formT_BR_M M $DMB
Mfix_branch_NEG         FAIL env BSRC=$FIX DEFS=-DNEG TAG=_FIXED_NEG bash $F/run_abc.sh formT_BR_M M $DMB
Mfix_x0                 PASS env BSRC=$FIX TAG=_FIXED bash $F/run_abc.sh formT_X0_M M $DXB
Mfix_x0_NEG             FAIL env BSRC=$FIX DEFS=-DNEG TAG=_FIXED_NEG bash $F/run_abc.sh formT_X0_M M $DXB
JOBS

grep -v '^\s*$' $D/build/suite_jobs.txt | xargs -d '\n' -P $P -I{} bash -c '
  line="{}"; set -- $line; job=$1; exp=$2; cmd=$(echo "$line" | sed -E "s/^[^ ]+ +[^ ]+ +//")
  start=$(date +%s); bash -c "$cmd" > '"$R"'/$job.log 2>&1; t=$(( $(date +%s) - start ))
  st=$(grep -E "Status" '"$R"'/$job.log | tail -1 | sed -E "s/.*Status: //")
  case "$st" in PASSED*) got=PASS;; FAILED*) got=FAIL;; *) got=UNKNOWN;; esac
  [ "$got" = "$exp" ] && v=OK || v=MISMATCH
  printf "%-24s expect=%-4s got=%-7s %-8s %5ss  %s\n" "$job" "$exp" "$got" "$v" "$t" "$st"' | sort > $D/results/formal_summary.txt
cat $D/results/formal_summary.txt
echo "jobs: $(wc -l < $D/results/formal_summary.txt)  mismatches: $(grep -c MISMATCH $D/results/formal_summary.txt)"
