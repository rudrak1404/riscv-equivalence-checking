#!/bin/bash
# Reproduce everything from scratch (WSL/Linux): build, directed probes, random campaigns, root-cause attribution,
# formal suite, summary.  Takes ~1.5 h on 16 cores.   usage: bash run_all.sh   env: P (parallel formal jobs)
set -u
D="$(cd "$(dirname "$0")" && pwd)"; cd $D
rm -rf results build/tmp; mkdir -p results build
log() { echo "[$(date +%H:%M:%S)] $*"; }

log "1/6 build simulators (A, B, patched B and partial-fix variants)"
bash harness/build.sh A B Bfix Bfix_F1 Bfix_F2 Bfix_F2F3 Bfix_F2F3F4 || exit 1

log "2/6 directed divergence probes"
python3 harness/directed.py            > results/directed.txt
python3 harness/confirm_fix.py --directed > results/directed_fix.txt

log "3/6 random co-simulation campaigns (golden vs A vs B vs patched B)"
bash harness/campaign.sh biased 0     8 400            # 3200 programs, hazard-biased register pool
bash harness/campaign.sh nobias 10000 4 250 --nobias   # 1000 programs, registers drawn from x1..x31
bash harness/campaign.sh x0     20000 4 250 --x0       # 1000 programs, 5% of writes target x0

log "4/6 root-cause attribution of every B failure"
python3 harness/attribute.py 8 > results/attribution.txt

log "5/6 formal suite"
P=${P:-8} TMO=${TMO:-1800} bash formal/run_suite.sh > results/formal_suite_stdout.txt

log "6/6 summary"
python3 harness/summarize.py > results/SUMMARY.md
cat results/SUMMARY.md
log "done"
