# Project 3 — Equivalence checking of two RISC-V processors

* **DUT-A**: `ultraembedded_riscv/core/riscv` (`riscv_core`, RV32IM) — upstream, unmodified.
* **DUT-B**: `jasonlin_cpu/src` (`CPU`, 5-stage RV32 subset with a serial instruction loader) — upstream, unmodified.

Method and results: **[REPORT.md](REPORT.md)**. Plan: [PLAN.md](PLAN.md). Raw numbers: `results/SUMMARY.md` (generated).

## Getting the code

The two designs are git submodules pinned to the exact upstream commits that were verified
(ultraembedded `7ae6f80`, jasonlin316 `7904e6a`). Their code is not copied into this repository.

```
git clone --recursive https://github.com/rudrak1404/riscv-equivalence-checking.git
# or, after a plain clone:  git submodule update --init
```

## Requirements (Linux / WSL2 Ubuntu)

```
sudo apt install yosys iverilog z3 python3
```

`yosys` provides `yosys-smtbmc` and `yosys-abc` (ABC). No commercial tools and no SymbiYosys are needed.
Tested with Yosys 0.52, Icarus Verilog 12.0, z3 4.13.3, Python 3.14.

## Reproduce everything

```
bash run_all.sh            # ~1.5 h on 16 cores; regenerates results/ from scratch
```

Steps performed by `run_all.sh`:

| step | command | output |
|---|---|---|
| build simulators (A, B, patched B, partial-fix variants) | `harness/build.sh` | `build/sim*` |
| directed divergence probes | `harness/directed.py`, `harness/confirm_fix.py --directed` | `results/directed*.txt` |
| random co-simulation, golden vs A vs B vs patched B | `harness/campaign.sh` | `results/cosim/` |
| root-cause attribution of every B failure | `harness/attribute.py` | `results/attribution.txt` |
| formal suite (42 jobs, expected-vs-actual check) | `formal/run_suite.sh` | `results/formal_summary.txt`, `results/suite/` |
| summary | `harness/summarize.py` | `results/SUMMARY.md` |

## Individual tools

```
python3 harness/directed.py                       # directed probes (gold/A/B)
python3 harness/run_cosim.py <seed0> <n> [--nobias] [--x0]
python3 harness/replay.py --brcex <i1> <i2> <gap> # replay a branch counterexample in simulation
python3 harness/minimize.py <seed> ...            # delta-debug a failing random program
python3 harness/vendor_check.py                   # why B passes its own vendor test (D2 masked by luck)
python3 harness/make_fixed_B.py [--out DIR] [F1 F2 F3 F4]   # build a patched copy of B
bash formal/run_alu.sh                            # exhaustive ALU equivalence (DEFS=-DNEG: negative control)
bash formal/run_mul.sh                            # MUL equivalence, all 32-bit operands
bash formal/run_abc.sh <top> <A|B> <depth>        # one BMC job with ABC (env: DEFS, TAG, BSRC, TMO)
bash formal/run_one.sh <top> <A|B> <depth>        # same job with yosys-smtbmc + z3 (cross-check engine)
python3 formal/gen_templates.py                   # regenerate formT_* wrappers from template descriptions
```

## Layout

```
golden/rv_model.py        ISA reference model + instruction encoders (ISA_COMMON)
harness/                  testbenches (tb_A.v, tb_B.v), program generator, campaign/attribution/replay tools,
                          make_fixed_B.py (patch script for root-cause confirmation)
formal/                   formal wrappers (form*.v), template generator, ABC / z3 runners, the suite
results/                  generated (run_all.sh)
build/                    generated binaries, AIGER/SMT2 files, counterexamples, patched copies of B
```

## Notes

* DUT-B writes its register file on the **negative** clock edge. All B formal runs use an explicit
  `$global_clock`-driven clock and `clk2fflogic`, so one solver step is half a cycle and the negedge write is
  modelled exactly (B depths are given in half-cycle steps). See REPORT.md, "Modelling B exactly".
* Every check has a **negative control** (a deliberately wrong specification) that must fail; the suite
  verifies this automatically.
