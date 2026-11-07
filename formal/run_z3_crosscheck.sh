#!/bin/bash
# Optional: cross-check the depth-88 DUT-B jobs with a second engine (yosys-smtbmc + z3, exact clk2fflogic model).
# Slow (~0.5-1 h per job). Deeper B jobs (>= 120 half-cycles) are infeasible for z3 and are covered by ABC only.
# usage: run_z3_crosscheck.sh     env: P (default 3), TMO (default 3600)   -> results/z3/*.log
D="$(cd "$(dirname "$0")/.." && pwd)"; F=$D/formal; R=$D/results/z3; mkdir -p $R
P=${P:-3}; export TMO=${TMO:-3600}
cat > $D/build/z3_jobs.txt <<JOBS
formB                 PASS env DEFS=-DNOMUL bash $F/run_one.sh formB B 88
formB_NEG             FAIL env DEFS='-DNOMUL -DNEG' TAG=_NEG bash $F/run_one.sh formB B 88
formR_B               PASS env DEFS=-DNOMUL bash $F/run_one.sh formR_B B 88
formR_B_NEG           FAIL env DEFS='-DNOMUL -DNEG' TAG=_NEG bash $F/run_one.sh formR_B B 88
formR_B_SMALLOPS      PASS env DEFS=-DSMALLOPS TAG=_SMALLOPS bash $F/run_one.sh formR_B B 88
formR_B_SMALLOPS_NEG  FAIL env DEFS='-DSMALLOPS -DNEG' TAG=_SMALLOPS_NEG bash $F/run_one.sh formR_B B 88
JOBS
grep -v '^\s*$' $D/build/z3_jobs.txt | xargs -d '\n' -P $P -I{} bash -c '
  line="{}"; set -- $line; job=$1; exp=$2; cmd=$(echo "$line" | sed -E "s/^[^ ]+ +[^ ]+ +//")
  bash -c "$cmd" > '"$R"'/$job.log 2>&1
  st=$(grep -E "Status" '"$R"'/$job.log | tail -1 | sed -E "s/.*Status: //"); echo "$job expect=$exp got=${st:-TIMEOUT}"'
