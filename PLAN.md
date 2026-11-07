# Project 3 — Equivalence Checking of Two RISC-V Processors

> **This is the original plan, written before the work started.** What was actually done, and where it
> deviates from this plan, is in [REPORT.md](REPORT.md) (section "Deviations from the plan"). Notably: no
> instruction-memory stub was needed (B is verified through its real serial loader), the main formal engine is
> ABC `bmc3` rather than `sat -seq`, and B's negedge register file is modelled exactly with `clk2fflogic`.

DUT-A: ultraembedded/riscv `core/riscv` (RV32IM + CSR, 6-stage-ish pipeline, mem_i/mem_d handshake interfaces)
DUT-B: jasonlin316/RISC-V-CPU (5-stage RV32 *subset* + vector ext., serial 8-bit instruction load, 64x32 imem, 32B dmem)

## 0. Key observations (from reading the RTL)
* B is NOT RV32I. Supported: ADD SUB AND OR MUL ADDI LW SW BEQ (+ custom vector op 0x57). No JAL/JALR/LUI/AUIPC/SLT/shifts/XOR/BNE/BLT, no CSR/traps.
* B has built-in non-standard behaviour: x0 is writable, PC hard-jumps at 248, dmem only 32 bytes (address wraps / out-of-range), imem 64 words, imem filled by 8-bit serial protocol (0xFE start .. 0xFF end), registers written on negedge, branch resolved in ID with 1-bit flush, load-use hazard comparator uses IF/ID fields for both sides.
* => "Full equivalence" is impossible. The deliverable is **equivalence on the common architectural subset (ISA_COMMON), under a documented environment constraint set, plus a catalogued list of divergences with counter-example programs.**

## 1. Equivalence definition
Observable architectural state after a program P of the common subset has retired:
`S = (x1..x31, data memory bytes in the shared window)`; x0 compared separately (spec says 0).
Two designs are *equivalent on P* iff S_A(P) == S_B(P). We also compare each against a Python golden ISA model (3-way), so a mismatch is attributed to the correct design.

Environment constraints (assumptions, must be listed in report):
 E1 only ISA_COMMON opcodes; E2 rd != x0 for writes (else B violates spec — reported as divergence D1); E3 data addresses in [0,28) word-aligned-or-not inside B's 32B window; E4 program length <= 62 instr, no PC>=248; E5 branch offsets forward & within the program, no loops (bounded termination); E6 no interrupts, no memory errors/stalls, reset vector 0.

## 2. Methodology (4 layers)
| Layer | What | Tool | Output |
|---|---|---|---|
| L0 | Golden RV32 subset ISA model (Python) | python | reference state |
| L1 | Differential co-simulation of A, B, golden on directed + constrained-random programs (hazard-biased: RAW chains, load-use, branch-after-load, back-to-back stores) | iverilog/verilator + python | mismatch DB, minimised counter-example programs |
| L2 | Formal instruction-level equivalence: wrap each core so imem is a symbolic input, regfile initial state is shared & symbolic; BMC (yosys `sat -seq N`, z3/boolector) proves "after K cycles, regfile[rd] == f(spec)" for each opcode, for A, for B; then A≡B by transitivity and by direct miter | yosys, z3 | proofs / CEX waveforms |
| L3 | Formal sequence/hazard equivalence: 2-instruction (and 3-instruction) symbolic sequences to cover forwarding, load-use, branch flush | yosys sat | proofs / CEX |
| L4 | Divergence catalogue + coverage report (what is proven, bounded depth, abstractions) | python/markdown | final report |

Abstractions used (declared in report): B's Instruction_Memory replaced by a symbolic-fetch stub (same port as `instr_o`), B's serial loader proved separately by simulation; A's caches/MMU/CSR disabled by params (SUPPORT_MMU=0, SUPPORT_SUPER=0), A's divider excluded (no DIV in ISA_COMMON), memories modelled as 1-cycle ack.

## 3. Tooling needed
* WSL2 Ubuntu: yosys 0.52 (present), verilator (present), iverilog + z3 + boolector (installed), riscv64-unknown-elf-gcc (present), python3.
* SymbiYosys was blocked by the auto-mode policy (external clone + sudo install). Plan uses raw yosys `miter`/`sat` instead; if you want sby, install it manually: `git clone https://github.com/YosysHQ/sby && sudo make -C sby install`.
* No commercial tools (JasperGold/VC Formal) assumed.

## 4. Directory layout
```
Formal/
  PLAN.md  README.md  REPORT.md
  ultraembedded_riscv/  jasonlin_cpu/        (cloned, untouched)
  golden/rv_model.py                          L0
  harness/tb_A.v tb_B.v run_cosim.py gen_prog.py    L1
  formal/wrap_A.v wrap_B.v spec.v *.ys run_formal.sh    L2/L3
  results/  (logs, CEX programs, tables)
```

## 5. Schedule (tonight)
1. Golden model + program generator/assembler (hand encoder, no toolchain dependency)
2. Harness A, harness B (+ serial loader driver), smoke tests
3. Run directed + 10k random programs, minimise & classify divergences
4. Formal wrappers + per-opcode proofs, then hazards
5. REPORT.md + README.md with reproduction steps
