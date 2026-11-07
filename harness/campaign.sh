#!/bin/bash
# Random co-simulation campaign: golden vs A vs B, plus the patched core (Bfix) on the same programs.
# usage: campaign.sh <name> <seed0> <shards> <per_shard> [--nobias] [--x0]
#   -> results/cosim/<name>_*.txt (A/B summary per shard), results/cosim/fix_<name>_*.txt (Bfix per shard),
#      results/cosim_<s0>_<n>[_nobias][_x0].json, results/fix_<...>.json (failure details, used by attribute.py)
D="$(cd "$(dirname "$0")/.." && pwd)"; N=$1; S0=$2; K=$3; P=$4; shift 4; F="$*"
mkdir -p $D/results/cosim
for ((i=0;i<K;i++)); do
  s=$((S0+i*P))
  python3 $D/harness/run_cosim.py $s $P $F   > $D/results/cosim/${N}_$s.txt 2>&1 &
  python3 $D/harness/confirm_fix.py $s $P $F > $D/results/cosim/fix_${N}_$s.txt 2>&1 &
done
wait
python3 - "$D/results/cosim" "$N" <<'PY'
import sys, json, glob, os
d, n = sys.argv[1], sys.argv[2]
tot = {"n": 0, "A_ok": 0, "B_ok": 0, "AB_eq": 0, "Bfix_ok": 0}
for f in glob.glob(os.path.join(d, f"{n}_*.txt")):
    r = json.loads(open(f).read().strip().splitlines()[-1]); [tot.__setitem__(k, tot[k] + r[k]) for k in ("n", "A_ok", "B_ok", "AB_eq")]
for f in glob.glob(os.path.join(d, f"fix_{n}_*.txt")):
    r = json.loads(open(f).read().strip().splitlines()[-1]); tot["Bfix_ok"] += r["Bfix_ok"]
print(json.dumps({"campaign": n, **tot}))
json.dump({"campaign": n, **tot}, open(os.path.join(d, f"summary_{n}.json"), "w"))
PY
