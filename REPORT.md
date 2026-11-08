# Equivalence Checking of Two RISC-V Processors: Project Report

Course project 3: methodology for equivalence checking of two RISC-V designs.
DUT-A: `ultraembedded/riscv` (`core/riscv`). DUT-B: `jasonlin316/RISC-V-CPU` (`src`).
Both designs are used unmodified. Every number in this report comes from `results/SUMMARY.md`, which
`run_all.sh` regenerates from scratch (see [README.md](README.md)).

## 1. Summary

The two cores cannot be fully equivalent: B implements only a small subset of RV32 and loads programs through
an unusual serial loader. We therefore define equivalence on the common instruction subset, under explicitly
stated environment constraints. It is checked with simulation and with formal methods, and the results of
one are used to confirm the other. Mutation analysis then measures how many injected bugs these checks find.

| technique | what it establishes |
|---|---|
| exhaustive leaf-level proofs | the two ALUs (ADD/SUB/AND/OR) and the two multipliers agree for all 32-bit operands |
| whole-pipeline formal checks on symbolic programs | each core computes the ISA result for every value of the symbolic operands, registers and op of a program template; B is checked through its real loader |
| direct A-vs-B miter | both cores run the same symbolic program side by side and must store the same value, with no specification in between |
| differential co-simulation (golden model vs A vs B) | 5,200 constrained-random programs and 17 directed probes |
| mutation analysis of the flow | single-operator bugs injected into A; checks whether the flow detects every bug that can affect the checked space |

Main results:

* DUT-A conforms to the ISA on everything checked. It matched the golden model on 5,200/5,200 random
  programs and 17/17 directed probes, and passed every formal check.
* DUT-B deviates from the ISA. It matched on 4,031/5,200 programs (77.5%). Six divergences (D1-D6) were
  found, five of them functional, and each was traced to specific RTL lines.
* The divergence catalogue is complete for the tested space. A copy of B with four minimal RTL fixes
  (F1-F4) matches the golden model on 5,200/5,200 programs and passes the formal checks the original fails.
  Every one of the 1,169 failing programs is attributed to specific divergences, with 0 unexplained.
* A and B are equivalent on the common subset wherever B's bugs are not triggered. Every failing program
  contains a BEQ or an x0 write (checked: 0 of 1,169 exceptions). The formal templates without branches or x0
  writes are proven on both cores against the same specification, and the direct A-vs-B miter proves them
  equal with no specification in between.
* Of 120 single-operator mutants of A, every one that can affect the checked
  space is killed (39 of 39), by simulation and by formal independently. The other 81 were each shown, from
  the RTL, to lie outside the checked space or to be equivalent. The analysis also exposed one gap in the
  formal templates, which was closed with a new register-file template.

## 2. The designs and the common subset

| | DUT-A (ultraembedded) | DUT-B (jasonlin316) |
|---|---|---|
| ISA | RV32IM (+ CSR, optional MMU) | ADD, SUB, AND, OR, MUL, ADDI, LW, SW, BEQ (+ one custom vector op) |
| pipeline | multi-stage with bypassing; separate 2-stage multiplier | classic 5-stage; branch resolved in ID |
| program memory | external fetch interface (`mem_i_*` handshake) | internal 64 words, filled by an 8-bit serial loader (`0xFE` start, bytes MSB-first, `0xFF` end) |
| data memory | external interface (`mem_d_*` handshake) | internal, 32 bytes |
| register file | posedge flops | written on the negative clock edge |

ISA_COMMON = {ADD, SUB, AND, OR, MUL, ADDI, LW, SW, BEQ}.

Equivalence is defined per program. For a program P drawn from ISA_COMMON, the observable architectural state after P
completes is S(P) = (x0..x31, the 32-byte data window). A and B are *equivalent on P* if S_A(P) = S_B(P). Each
core is also compared with a Python golden model (`golden/rv_model.py`), so every mismatch is attributed to the
core that is wrong.

Environment constraints (assumptions shared by all checks):

| | constraint | reason |
|---|---|---|
| E1 | only ISA_COMMON opcodes | B implements nothing else |
| E2 | no writes to x0, except in the x0 campaign, x0 probes and x0 template | lets D1 be studied separately |
| E3 | word-aligned data addresses inside B's 32-byte window | B has 32 bytes; A traps on misaligned LW/SW |
| E4 | at most 62 instructions; PC never reaches 248 | B's 64-word memory and its hard-wired PC limit at 248 |
| E5 | forward branches only (loop-free programs) | guarantees termination within a fixed cycle budget |
| E6 | no interrupts or memory errors; A's memories accept every request with 1-cycle latency | common, simple memory behaviour |
| E7 | no instruction byte equal to 0xFE or 0xFF | these bytes are B's loader markers (see D4) |

## 3. Methodology

### 3.1 Golden model and differential co-simulation (`golden/`, `harness/`)

* `golden/rv_model.py`: ISA reference model and instruction encoders for ISA_COMMON.
* `harness/tb_A.v`: testbench for A with 1-cycle instruction and data memories. Fetches past the end of the
  program return NOPs.
* `harness/tb_B.v`: drives B exactly as the vendor testbench does, through the real serial loader.
* `harness/gen_prog.py`: constrained-random program generator, hazard-biased by default. A small register pool
  produces many read-after-write chains, load-use pairs and branches on just-written registers. `--nobias`
  draws registers from x1..x31, and `--x0` makes 5% of writes target x0.
* `harness/run_cosim.py`: runs the golden model, A and B on each program and compares all 32 registers and the
  data window. A dumped value containing X/Z bits counts as a mismatch.
* `harness/directed.py`: 17 directed probes, each isolating one hypothesis: branch condition, RAW distance into
  a branch, load into a branch, forwarding, load-use, x0, loader byte.
* `harness/minimize.py`: delta-debugging that reduces a failing program to a minimal counterexample.

### 3.2 Formal verification (`formal/`)

#### Leaf-level proofs

* `alu_eq.v`: a miter of A's `riscv_alu` and B's `ALU` for {ADD, SUB, AND, OR}, proven with Yosys `sat` for all
  2^64 operand pairs.
* `mul_eq.v`: A's real 2-stage `riscv_multiplier` (opcode MUL, operands presented in cycle 1) against B's `ALU`
  in MUL mode, for all 32-bit operands, using yosys-smtbmc with z3.
  * A plain z3 run did not finish in 900 s. It had to prove that the low 32 bits of A's 65-bit product of
    zero-extended operands equal a 32-bit product.
  * The working flow first applies only equivalence-preserving Yosys rewrites (`opt`, `wreduce`). With the
    opcode fixed to MUL, these narrow A's product to its low 32 bits, and the proof then completes in under a
    second.
  * The result does not depend on `wreduce`. With `opt` alone, A's multiplier is still 33x33->32, and the proof
    also passes.

#### Whole-pipeline checks

Each wrapper builds a short program whose fields are symbolic
constants (`anyconst`). It runs that program through the real core interfaces and asserts that the value the
program stores to address 0 equals the ISA specification.

| template | program (symbolic fields in *italics*) | what it exercises |
|---|---|---|
| ALU, fixed registers (`formA`, `formB`) | `addi x1,`*i1*`; addi x2,`*i2*`; `*OP*` x3,x1,x2; sw x3,0` | data path; forwarding at distance 1 and 2 |
| ALU, symbolic registers (`formR_*`) | as above, with *ra*, *rb*, *rd* in x1..x31 | adds register aliasing (*ra*=*rb*, *rd*=*ra*, ...) |
| MUL integration (`formR_*` with `-DSMALLOPS`) | as above, including MUL, operands in [-8, 7] | MUL through the real pipeline, with registers, op and timing symbolic |
| branch (`formBR_*`) | `addi x1,`*i1*`; addi x2,`*i2*`;` *gap* NOPs (0-3)`; beq x1,x2,+12; addi x5,7; addi x6,8; add x7,x5,x6; sw x7,0` | taken and not taken; RAW distance 1-4 into the branch |
| load/store (`formT_LU_*`) | `addi `*ra*`,`*i1*`; sw `*ra*`,`*off*`; lw `*rb*`,`*off*`;` *gap*`; add `*rd*`,`*rb*`,`*rb*`; sw `*rd*`,0` | store->load through memory; load-use at gap 0-2 |
| x0 (`formT_X0_*`) | `addi x0,x0,`*i1*`;` *gap*`; add `*rd*`,x0,x0; sw `*rd*`,0` | x0 stays 0, with read distance 1-4 |
| register file (`formT_RF_*`) | `addi `*ra*`,`*i1*`; addi `*rb*`,`*i2*`; sw `*rb*`,`*off*`;` *gap* NOPs (0-4)`; add `*rd*`,`*ra*`,`*rb*`; sw `*rd*`,0` | operands read from the register-file array itself (gap >= 3), not the bypass network; any register pair, any store offset |

* DUT-A is connected through its real `mem_i_*`/`mem_d_*` handshakes, with an 8-word data RAM in the
  wrapper. Caches and MMU are disabled by parameters (`SUPPORT_MMU=0`, `SUPPORT_SUPER=0`).
* DUT-B is verified with no abstraction of its fetch path. The wrapper feeds the serial byte stream into
  `instr_i`, and reads the result back through B's own observation port (`DataOrReg`/`address`/`vout_addr`).

The `formT_*` wrappers are generated by `gen_templates.py`, which writes an A version, a B version and a
miter version of each template from one description, so the program and the symbolic fields are identical in
all three.

The register-file template was added after the mutation analysis (section 8) showed that all the other
templates read their operands through the bypass network: a register written two or fewer instructions before
its use never comes from the register-file array. Five mutants of A's register file and its write-enable
decode survived formal for that reason and were caught only by simulation. The new template detects all five.

#### Direct A-vs-B miter

The `formT_*_M` wrappers instantiate A and B together. Both cores receive the same symbolic program (the same
`anyconst` fields), A through its memory handshakes and B through its serial loader. The assertion is that the
value A stores to address 0 equals the value B stores there:

```
always @* if (cnt == T + 4) assert (a_got && a_res == b_res);
```

No specification appears in this check, so it shows A = B directly instead of deriving it from two proofs
against the same formula. Both cores are modelled together with `clk2fflogic` (B needs it, and A is exact
under it as well). Each miter has a negative control (`a_res + 1 == b_res` must fail). The miter is run on the
original B and on the patched B.

#### How complete a template check is

Each template asserts at one fixed cycle, and apart from the
`anyconst` symbols the wrappers have no free inputs. A BMC run whose depth reaches that cycle therefore covers
every behaviour of the template. A "PASSED (bounded)" result is therefore a proof for all values of the
symbolic fields of that program shape. Coverage is limited by which program shapes exist, since the depth is
always enough.

#### Engines

* Main engine: ABC `bmc3` on an AIGER export (`run_abc.sh`: `fold; strash; bmc3`). This is the engine
  SymbiYosys uses for `abc bmc3`. SymbiYosys itself was not installed; plain Yosys provides everything needed.
* Second engine: yosys-smtbmc with z3 (`run_one.sh`). On every B job z3 could finish, it agreed with ABC
  (`evidence/z3_crosscheck_B.txt`).

#### Checks on the checks

* Every passing check has a negative control: the same check with a deliberately wrong specification. It
  must fail, which shows the assertion is reachable and the check is not vacuous.
* Two sanity checks on the AIGER flow:
  * An assertion `i1 == 0` must fail, which shows the symbolic constants are free and not zero-initialised.
  * `i1` must never change, which shows they really are constant.
* `run_suite.sh` records the expected outcome of every job and flags any mismatch automatically.

### 3.3 Modelling B exactly (negedge register file)

B writes its register file on the negative clock edge, so a value written back in a cycle is readable in the
second half of that same cycle. A single-clock BMC model treats this negedge flop like a posedge flop, which
delays every register write by one cycle. In our first B runs this produced a spurious counterexample: a BEQ
at RAW distance 3 that simulation, which is exact, showed to be correct.

All B formal runs therefore use an explicit clock (`always @($global_clock) clk <= !clk;`) and Yosys
`clk2fflogic`. One solver step is then half a cycle, and both edges are modelled exactly; B depths are given in
half-cycle steps. Under this model the spurious counterexample disappears, and every real divergence is still
found. DUT-A has no negedge logic, so its standard `async2sync`/`dffunmap` flow is exact.

### 3.4 Root-cause confirmation and attribution

`harness/make_fixed_B.py` builds a copy of B in `build/` with up to four minimal fixes (F1-F4, section 5). The original
sources are never touched. Two analyses use these copies:

* Confirmation: the fully patched core (Bfix) must match the golden model on every program and pass every
  formal check that the original fails.
* Attribution (`harness/attribute.py`): every failing program is re-run on the partial-fix variants F1, F2,
  F2+F3, F2+F3+F4 and F1-F4. The first variant that passes names the divergences the program needs to fail.

### 3.5 Relation to existing flows

The standard open flow for formal RISC-V verification is riscv-formal. It checks a single core against the ISA,
one instruction at a time, through the RISC-V Formal Interface (RVFI): a trace port that reports every retired
instruction with its operands, results and memory access. Neither core has an RVFI port (checked: no `rvfi`
signal in either source tree). Adding one means writing a retirement monitor inside each pipeline, which is
new, unverified RTL inside the designs under test, and riscv-formal would still check each core against the
ISA rather than against each other. This project keeps both designs unmodified and observes them only through
their existing interfaces, so it uses whole-program templates instead, and compares the two cores directly
with the miter of section 3.2.

## 4. Results

### 4.1 Co-simulation (5,200 random programs)

| campaign | programs | A = golden | B = golden | A = B | patched B = golden |
|---|---|---|---|---|---|
| biased (hazard-heavy) | 3,200 | 3,200 (100%) | 2,452 (76.6%) | 2,452 (76.6%) | 3,200 (100%) |
| unbiased registers | 1,000 | 1,000 (100%) | 914 (91.4%) | 914 (91.4%) | 1,000 (100%) |
| x0 writes allowed | 1,000 | 1,000 (100%) | 665 (66.5%) | 665 (66.5%) | 1,000 (100%) |
| total | 5,200 | 5,200 (100%) | 4,031 (77.5%) | 4,031 (77.5%) | 5,200 (100%) |

A matches the golden model on every program, so every A != B case is a deviation of B.

### 4.2 Root-cause attribution of all 1,169 B failures

| fix set needed | biased | unbiased | x0 | total |
|---|---|---|---|---|
| D1 only | 0 | 0 | 124 | 124 |
| D2 only | 413 | 63 | 90 | 566 |
| D2 + D3 | 159 | 6 | 39 | 204 |
| D2 + D3 + D6 | 176 | 17 | 40 | 233 |
| D1 together with branch divergences | 0 | 0 | 42 | 42 |
| unexplained | 0 | 0 | 0 | 0 |

Every failing program contains a BEQ or an x0 write (0 exceptions among 1,169). So in every simulation, B's ALU,
forwarding, load/store and load-use logic agree with the ISA and with A.

### 4.3 Formal suite (60 jobs, 0 mismatches against the expected outcome)

| check | DUT-A | DUT-B | patched B | miter A vs B | miter A vs patched B |
|---|---|---|---|---|---|
| ALU, fixed registers | proven | proven | n/a | | |
| ALU, symbolic registers | proven | proven | proven | proven equal | |
| MUL integration (operands in [-8, 7]) | proven | proven | n/a | proven equal | |
| branch, all cases | proven | counterexample | proven | counterexample | proven equal |
| branch, equal operands, RAW distance >= 3 | | proven | | | |
| branch, equal operands, RAW distance 1-2 | | counterexample (D3) | | | |
| branch, unequal operands | | counterexample (D2) | | | |
| load/store and load-use | proven | proven | proven | proven equal | |
| x0 stays zero | proven | counterexample (D1) | proven | counterexample | proven equal |
| register-file path | proven | proven | | proven equal | |
| ALU, leaf level, all 2^64 inputs | proven, A = B | | | | |
| MUL, leaf level, all 32-bit operands | proven, A = B | | | | |
| full 32-bit MUL inside the whole pipeline | inconclusive (time limit) | inconclusive (time limit) | n/a | | |

* Every "proven" entry has a negative control that fails, and both anyconst sanity checks behave as required.
* Solver time (as reported by ABC) is under 300 s for every job except four. The A register-file proof takes
  570 s and the load/store miter takes 708 s. The B and miter register-file proofs take 11,216 s and 12,558 s
  and run with no time limit. The four full-MUL jobs stop at their 1,800 s limit. (The wall-clock times in
  `results/formal_summary.txt` for this run are longer, because the run was paused part-way through.)
* A and B are each proven against the same specification formula in each template, and the miter proves the
  same equalities directly, with no specification. Where B has a divergence (branch, x0), the miter finds a
  counterexample against the original B and proves A equal to the patched B.

#### Example counterexample (D2)

This instance of the branch template has `i1 = 0x100`, `i2 = 0x80` and gap 3, so there
is no hazard.

* The specification and A store 15: the branch is not taken.
* B stores 7. It executes the instruction after the BEQ, then still jumps to the target, skipping `addi x6`.
* The patched core stores 15.

Confirmed in simulation with `harness/replay.py --brcex 0x100 0x80 3`.

## 5. Divergence catalogue (DUT-B)

| ID | behaviour | evidence | RTL cause | fix (patched copy only) |
|---|---|---|---|---|
| D1 | x0 is writable: `addi x0,x0,5` makes x0 = 5, and later reads of x0 (including as a base address) see the corrupted value | probe X0_WRITE; formal x0 counterexample; 166 of the x0-campaign failures need F1 | `Registers.v`: the write enable is not qualified with `RDaddr_i != 0` | F1: `if (RegWrite_i && RDaddr_i != 5'd0)` |
| D2 | BEQ always redirects the PC. When the operands differ, the instruction after the BEQ still executes and the PC then jumps to the target, so a not-taken branch behaves like a taken branch with a delay slot | probes BR_NE_*; formal counterexample (unequal operands); 1,003 failing programs are fixed by fix sets containing F2 alone or with F3/F4 | `CPU.v`: `pcSelect.select_i` is `isBranch` instead of `PC_Branch_Select` | F2: select with `PC_Branch_Select` |
| D3 | No operand forwarding into the ID-stage branch compare. If a source register is written by an instruction 1 or 2 ahead, or by a LW directly ahead, the compare uses the stale value | probes BR_*_raw_d1/d2 and BR_EQ_lw_d1; formal counterexample (equal operands, distance 1-2) | `CPU.v`: `RegEqual` compares the register-file outputs directly | F3: stall a BEQ in ID while ID/EX or EX/MEM will write one of its sources |
| D4 | Instruction bytes 0xFE/0xFF corrupt the program load, e.g. `addi x1,x0,-1` (top byte 0xFF) | probe LOADER_FF_BYTE | loader marker decoding (`CPU.v`, `Instruction_Memory.v`) | none: a protocol limitation, handled by constraint E7 |
| D5 | The load-use hazard unit is miswired and stalls one cycle after every load, whether or not the next instruction depends on it | code inspection; performance only, not functionally observable, not measured | `CPU.v`: `HazradDetect.ID_EXrd_i` is driven by `IF_ID_inst_o[19:15]` (the ID stage's own rs1) instead of the ID/EX destination | not needed functionally |
| D6 | A BEQ that is stalled resolves anyway. The redirect is lost because the PC is held; the IF/ID flush deletes the branch; and IF/ID loads the next instruction's PC and offset while holding the branch. Because of D5, this hits any BEQ directly after any LW | probes BR_*_after_lw_indep; 233 failing programs need F4 | `CPU.v`: branch resolution is not gated by the stall. `IF_ID.v`: on a stall only `inst_o` is held, while `pc_o`/`pcIm_o` keep updating | F4: gate branch resolution with the stall; hold `pc_o`/`pcIm_o` on a stall |

With only F1-F4 applied (`build/jasonlin_fixed`, generated), the core matches the golden model on all 5,200
programs and on every directed probe except D4. It also passes the formal branch, x0, load/store and ALU checks.

#### Checked against upstream

The copy used is identical to upstream `master` at commit `7904e6a` ("Chip tested
successfully"), which is the latest commit. Every RTL line cited above is present there:

| divergence | file:line in upstream `master` |
|---|---|
| D1 | `Registers.v:49` |
| D2 | `CPU.v:228` |
| D3 | `CPU.v:136` |
| D5 | `CPU.v:385-387` |
| D6 | `IF_ID.v:34-37`, `CPU.v:236,284` |

The only other upstream branch, `mismochi-pre-APR` (pull request #1), differs only in the output display mux. Its
register file, IF/ID stage and hazard unit are identical, so it has the same divergences.

#### Why B passes its own test

The vendor test program (`dat/instruction2.txt`) contains a loop. Its exit BEQ
(`beq x16,x8,8`) is followed directly by an unconditional back-branch (`beq x0,x0,-24`).

* When the exit condition is false, D2 makes B jump to the exit target anyway, but it also executes the next
  instruction. That instruction is the back-branch, which redirects into the loop again, so the result
  happens to be correct.
* The branch operands are written five instructions earlier (so D3 is not triggered), and the program never
  writes x0 (so D1 is not triggered).

Inserting one NOP before the back-branch gives a semantically identical program. On it, B leaves the loop
after the first iteration (x16 = 14 instead of 0), while A and the patched core stay correct.
Reproduce with `python3 harness/vendor_check.py`.

## 6. Problems found during the work, and how they were resolved

The methodology caught several mistakes in the verification setup. Each was fixed, and everything it affected was
re-run.

1. Instruction-memory wrap-around in A's testbench. Fetches past 1 KB wrapped around and re-ran the program,
   giving 43 false A failures in the first run. Fetches past the end now return NOPs, and A has matched the golden
   model on every program since.
2. B's loader-reserved bytes (D4). The first random programs contained immediates such as -1, which B's
   loader cannot carry. This led to constraint E7 and the generator filter.
3. A spurious formal counterexample caused by single-edge modelling of B's negedge register file (section 3.3). All
   B formal results were discarded and redone with `clk2fflogic`.
4. Solver capacity. z3 did not finish B checks deeper than about 100 half-cycles within an hour. The
   Boolector in apt (version 1.5, from 2012) cannot read the SMT-LIB2 these tools produce. Switching to ABC `bmc3`
   brought these checks down to seconds or minutes, and agreement with z3 was checked wherever z3 finished.
5. Template errors caught by the expected-outcome check:
   * The load/store template first required only some of its words to be loadable (E7). A symbolic `rb = 31`
     encodes a 0xFF byte.
   * A branch negative control was ineffective when operands were forced equal.
   * The first x0 template read x0 before the write had retired, which made B's corruption invisible.

   Each was fixed, confirmed in simulation where relevant, and re-run.
6. A coverage gap in the formal templates, found by mutation analysis (section 8). Five mutants of A were
   caught by simulation but by no formal template, because every template read its operands through the bypass
   network. The register-file template was added, it detects all five, and the whole suite and the mutation
   analysis were re-run with it.
7. The first mutation run reported formal results as unknown, because the shell runners do not handle the space
   in the project path. The mutation driver now runs from a space-free path and refuses paths with spaces, and
   the run was repeated.

## 7. MUL

* Datapath: proven equal for all 32-bit operands at leaf level, with A's real pipelined multiplier against
  B's ALU.
* Integration: proven through both whole pipelines, with registers, op and timing symbolic, for operands in
  [-8, 7]. On B, operands -8..-1 encode as 0xFF bytes, so constraint E7 limits the B check to 0..7.
* Simulation: MUL appears throughout the 5,200 random programs.

## 8. Mutation analysis of the verification flow

The negative controls show that each assertion can fail. Mutation analysis (`harness/mutate_A.py`) checks
whether the flow as a whole detects bugs placed in the RTL of an actual core.

Method:

* Mutants are made of DUT-A, the core that passes everything, on copies under `build/mutants`. Each mutant
  changes one operator or constant on one line of the pipeline RTL (fetch, decode, decoder, issue, exec, ALU,
  LSU, multiplier, register file, pipeline control). The operators are `+`/`-`, `==`/`!=`,
  `&&`/`||`, `&`/`|`, dropping a `!` or `~`, and flipping a 1-bit constant.
* There are 1,136 mutation sites. A fixed-seed sample of 120 is checked, together with an unmutated copy
  (m000), which must never be flagged.
* A mutant is killed if simulation or formal detects it. Simulation runs the 17 directed probes and 300
  random programs (200 hazard-biased, 100 unbiased) against the golden model and stops at the first mismatch.
  Formal runs all six A templates (ALU, MUL integration, branch, load/store, x0, register file), with a 900 s
  limit each.
* Every survivor is then classified by reading A's RTL (`harness/classify_mutants.py`, with file:line reasons).
  A survivor counts against the flow only if it can change behaviour inside the checked space.

Results (`results/mutation.txt`, `results/mutation_classified.txt`):

| | mutants |
|---|---|
| valid (all 120 compile) | 120 |
| killed | 39 |
| killed by simulation / by formal / by both | 39 / 39 / 39 |
| survived: change only instructions outside ISA_COMMON (shifts, CSR, JALR, byte loads, ...) | 31 |
| survived: equivalent mutants (dead logic, 1-bit pointer where +1 = -1, unelaborated code, ...) | 18 |
| survived: affect only illegal-instruction detection | 16 |
| survived: masked by the environment (misaligned access, memory stall, exceptions; E3/E6) | 12 |
| survived: no architectural effect (privilege, CSR strobes, reset state) | 4 |
| survived and unclassified | 0 |

The unmutated copy survives, as required. Every mutant that can affect the checked space is killed: 39 of 39.
No formal job ended unknown. Kills per formal template: ALU 23, MUL integration 27, branch 25, load/store 29,
x0 14, register file 29.

The analysis also found a gap in the formal templates. In the first run, without the register-file template, formal killed 34
mutants and simulation 39. The five simulation-only kills were the register-file write select for x16
(`riscv_regfile.v:216`), three terms of the write-enable (`rd_valid`) decode (`riscv_decoder.v:139,162,163`;
with `==` turned into `!=`, almost every instruction, stores and branches included, writes its rd field) and the
E2-stage destination index (`riscv_pipe_ctrl.v:328`). All five corrupt the register-file contents. The
older templates could not see this, because they read every operand through the bypass network, never from
the array. The register-file template (section 3.2) was added for this. It is the only formal check that
kills these five, and with it formal detects every killed mutant without help from simulation.

## 9. Limitations

* All results hold under constraints E1-E7. Misaligned accesses, out-of-window addresses, loops and interrupts are
  not covered.
* For DUT-A, the memory interfaces are modelled as always-accept with 1-cycle latency. Back-pressure and memory
  errors are not exercised.
* D5 is reported from code inspection only; its cycle cost was not measured.

## 10. Deviations from the plan ([PLAN.md](PLAN.md))

* No instruction-memory stub was needed for B: it is verified through its real serial loader.
* The main formal engine is ABC `bmc3`. Yosys `sat -seq` ran out of memory on B, and z3 was too slow at B's depth.
* B's negedge register file needed the two-edge `clk2fflogic` model, which the plan did not anticipate.
* Root-cause confirmation with patched copies of B, and the attribution analysis, were added beyond the plan.
* The direct A-vs-B miter, the register-file template and the mutation analysis were also added beyond the plan.

## 11. Reproduction

```
bash run_all.sh       # build, probes, campaigns, attribution, 60-job formal suite, mutation analysis, summary
```

Requirements and individual commands are in [README.md](README.md). The optional z3 cross-check is
`formal/run_z3_crosscheck.sh`.
