"""Print the values of top-level signals in a yosys-smtbmc counterexample VCD.
usage: vcd_vals.py <file.vcd> sig1 sig2 ...   (anyconst inputs are constant, so last value == value)"""
import sys, re
path, names = sys.argv[1], sys.argv[2:]
txt = open(path).read()
defs, body = txt.split("$enddefinitions", 1)
ids = {}
scope = []
for line in defs.splitlines():
    t = line.split()
    if not t: continue
    if t[0] == "$scope": scope.append(t[2])
    elif t[0] == "$upscope": scope.pop()
    elif t[0] == "$var" and len(scope) == 1 and t[4] in names and t[4] not in ids:
        ids[t[4]] = t[3]
last = {}
for tok in body.split():
    m = re.match(r"^b([01xz]+)$", tok)
    if m: pending = m.group(1); continue
    if tok in ids.values() and 'pending' in dir():
        for n, i in ids.items():
            if i == tok: last[n] = pending
        del pending
    elif len(tok) >= 2 and tok[0] in "01" and tok[1:] in ids.values():
        for n, i in ids.items():
            if i == tok[1:]: last[n] = tok[0]
for n in names:
    v = last.get(n)
    print(n, "=", "?" if v is None else (hex(int(v.replace('x', '0').replace('z', '0'), 2)) + f"  ({v})"))
