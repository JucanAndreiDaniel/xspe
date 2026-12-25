# PPU to x86-64 in xspe: instruction selection and the recompiler

The recompiler `src/rec` translates guest code into x86-64 machine code at run time, and keeps it in a code cache.
Nobody writes a translation rule for one instruction. The PPU and x86-64 have descriptions in the core vocabulary,
and the selection comes from a match of their semantics. At build time, the plans become emitters. An instruction
with no plan calls the interpreter, so the coverage changes only the speed, never the results.

Read these documents before you change this area. This file follows them, and they win if the two do not agree:

- `docs/isel.md`: the selection, its status and the list of the covered PPU instructions.
- `docs/rec.md`: the recompiler (emitters, register map, blocks, code cache, tests).
- `docs/meta.md`, "Proofs": the SAT proofs of the plans.
- `docs/cost.md`: the prices. `src/isa/x86/README.md`: the host description.

## Contents

1. Parts and files
2. Symbolic execution (`symexec.lisp`)
3. Tiles for PPU expressions (`src/isel/guest-ppc.lisp`, `src/isel/pair.lisp`)
4. Proofs and verification
5. From plan to emitter
6. The register map of the recompiler
7. Blocks, the code cache and the run loops
8. Code generation and run-time concerns
9. Status and next steps
10. Rules

## 1. Parts and files

The selection (`src/isel`, package `ISEL`):

| File | Role |
| --- | --- |
| `src/isel/symexec.lisp` | runs a semantics body symbolically. The result is what the body writes, as expressions over what it reads. |
| `src/isel/guest.lisp` | the guest side that all pairs share: register and flag fields, the assumed field values and the variants, the writes, the guards (`guest-guards`) |
| `src/isel/match.lisp`, `tile.lisp` | the generic matcher: canonical forms (`canon`, `simp`), unification, `cover`, `defrewrite`. It names no ISA. Each pair binds its tiles, costs and leaves. |
| `src/isel/x86.lisp` | the x86-64 host layer: the tiles (one for each form, and its memory variant), the flag pairs, the costs |
| `src/isel/guest-ppc.lisp`, `src/isel/pair.lisp` | the PowerPC guest front end and generic pair matcher (`cmake/pairplans.cmake` derives the PPU to x86-64 pair) |
| `src/isel/prove.lisp` | the SAT proofs of the plans |
| `src/isel/egraph.lisp`, `src/isel/synth.lisp` | the search of the plans with the e-graph and with CEGIS |
| `src/isel/search.lisp` | one search driver for all pairs (`search-variants`), with a strategy: tree cover, e-graph or CEGIS |
| `src/isel/verify.lisp` | what all pairs check their plans with: `prove-writes` and `verify-plans` |
| `src/isel/spugrv.lisp`, `src/isel/grvspv.lisp` | the SPU to `core:grv` to SPIR-V lowering. It uses the same method. |

The host and the recompiler:

| File | Role |
| --- | --- |
| `src/isa/x86/defx86.lisp`, `gen/*.lisp` | the `defx86` forms from the Intel SDM. `tools/sdmgen` generates `gen/`, and git keeps the result. Never edit `gen/`. |
| `src/isa/x86/enc.lisp`, `tables.lisp` | `x86-emit`, `x86-emit-mem` and `x86-decode`, over one encoding word for each form |
| `src/isa/x86/cost.lisp`, `cost/*.lisp` | `x86-form-cost` from the tables of ucas. `XSPE_COST_CPU` selects the model at build time. |
| `src/rec/regmap.lisp` | `define-regmap` and `define-auto-regmap`: installs a guest register map, checks it at build time and makes the run-time tables (`cmake/recpairs.cmake` makes the PPU map) |
| `src/rec/hosts.lisp` | the code cache as host interfaces (`host-code-reset`, `host-code-commit`) |
| `src/rec/emit.lisp` | guest registers in host registers, the trampolines, the interpreter calls |
| `src/rec/gen.lisp` | `gen-emitter`: a run-time emitter from an isel plan |
| `src/rec/block.lisp` | the translation of blocks, the block table |
| `src/rec/ppc.lisp` | the shared PowerPC guest glue (`define-rec-guest`, decode dispatch, state offsets, `rec_step`, `host-code-run`, `rec-run`, `rec-run-one`, scheduler step) |

When x86 is the CPU host of the build, `XSPE_COST_CPU` is `auto` by default. Then the build uses the model of the
CPU that builds, or `generic` when no model agrees. When x86 is not the CPU host of the build, its tests use `znver4`.

Only `src/rec/ppc.lisp` in `src/rec` knows the PowerPC guest. `cmake/recpairs.cmake` derives the register map from `define-auto-regmap` (`src/rec/regmap.lisp`). The other files are neutral. Another CPU host
needs its own versions of `regmap.lisp`, `emit.lisp` and `gen.lisp`. `docs/isa.md` ("As a host") lists their
interface.

## 2. Symbolic execution

`(symexec body)` interprets a `definsn` body over symbolic values:

- Variables hold expressions. `let`, `setq` and `psetq` change them. Register writes and other places (a GPR, CR,
  XER, memory) become **recorded writes**.
- A call that can have an effect (a `defhost`, a write to guest memory) counts as a write, so symexec never drops
  it.
- symexec folds a test when the test is constant under the **field assumptions** of the ISA. For the PPU, these are
  `rc = oe = 0`, and register fields that are not zero and are all different.
- For a test that it cannot fold, symexec merges the two branches into `(if test a b)`. A place that one branch does
  not write keeps its old value.
- symexec reads the readers of the state struct as pure functions (`*pure-fns*`). A read after a write of the same
  place gives the written value.
- A branch that calls the host under a test on fields becomes a guard (`mfspr` of TB).

Thus `add`, under the assumptions, writes exactly `(gpr rt) := (wrap 64 (+ (gpr ra) (gpr rb)))`. The record and
overflow forms are separate *variants* (section 5).

## 3. Tiles

- **The guest.** A PPU instruction gives the expressions to cover: each write of a GPR, a state slot or guest
  memory. `ppu-effects` lists the writes in program order: GPRs `(:gpr f)`, state slots `(:slot s width)` (`cr`,
  `xer`, `lr`, `ctr`, `npc`, `vrsave`) and guest memory `(:store)`. The selection covers each write alone.
- **The places.** The PowerPC declares its registers (`defregs ppu`). Thus `canon` reads an FPR as `(:rf fpr n)` and
  a field as `(:flag xer ca)`. The writes of the fields of one register are one write of it.
- **The host.** An x86-64 tile is a form with one 64-bit or 32-bit GPR result (or a memory destination), and GPR or
  immediate inputs. Its result expression comes from its body, run symbolically on the x86 state. The flags that the
  guest does not read go away. The selection uses only the forms that the build CPU runs and that the cost model
  prices.
- **Values.** Each value is a register value: results are `(wrap 64 ...)`, and narrower operands are `(wrap w v)`.
  - A register input binds a subtree only when that subtree is a 64-bit value, or when the tile uses it only modulo
    2^64.
  - An immediate binds a constant whose range fits (`const-range`), or any value that the tile uses only modulo 2^w.
  - A constant in a register costs its `MOV r64, imm64`.
- **Memory.** The host is little-endian, and the guest memory is flat at `r9`. Thus a guest access of n bits at `a`
  is the host access at `[r9 + (wrap 32 a)]`, with a byte swap (`guest-memory-model`). The SDM's MOVBE reads as
  `(bswap 32 (x86-mem 32 addr))`, so `lwz` becomes `ADD r32` (the address) and `MOVBE`.
- **Normal forms.** A simplifier (`simp`) and `defrewrite` identities (`~a + b + 1 = b − a`, `~a + 1 = −a`) make
  equal values look equal. Add an identity as a `defrewrite`. Never add a special case for one instruction.
- **Flag pairs.** `(:cc producer consumer)` is a form that only sets flags (CMP, TEST, BT), and then SETcc (with
  MOVZX) or CMOVcc.
- **Static choices.** The translator knows the fields of the guest and `PC` at translation time (`static-p`). `static-split`
  moves each static test to the top. `cover` makes it a plan node `(:static test a b)`, which the emitter decides.
- Two-address forms (`ADD dest, src`) read their destination. The emitter copies the first input into the result
  register when the two are different.
- The memoized cover with the lowest cost wins (`x86-form-cost`, summed as `cost-units`).
- The selection never uses weakly ordered stores (MOVNTI, MOVDIRI), because the semantics do not model the order.

The build searches the plans one time into `<build>/gen/ppcx86pl.lisp` (`cmake/isplans.cmake`). The lowering and
the tests that run recompiled code (`rec_diff`, `rec_bench`, `rec_disc`) load that file and do not search again.

## 4. Proofs and verification

- **Proofs.** SAT proves each cover (a plan for a variant) (`src/isel/prove.lisp`, `ppcx86p.lisp`, `docs/meta.md` "Proofs"). The prover
  proves a PPU variant write by write, under its guards, with the register fields free. Two register fields with
  equal values name one register (the constraints of Ackermann). Thus it proves guards such as `(/= ra rt)` and the
  `(RA|0)` forms, and does not assume them.
  - The guest side is the expression that `symexec` gets from the semantics, before `simp` and the memory model.
    Thus the proof also covers the normalizers and the memory model.
  - `symexec`, the Tseitin encoding and the solver stay trusted.
  - Result (`docs/meta.md`): 187 of 187 PPU variants of 121 instructions proved, 0 refuted.
  - Floats: no CPU pair covers float arithmetic yet. A float rule needs a derivation (an identity of operations or an
    exact case). Else the report counts it as "not proved".
- **Verification on samples** stays as a second check. `verify-ppu` runs the PPU instruction and the x86 plan
  (through the x86 semantics) on random registers and immediates, half with equal operands. It compares the full
  state: GPRs, slots, exceptions and the bytes stored. It runs in ctil, and in ECL under `XSPE_ECL_ORACLE`.
- A plan that fails is a bug in a description, the simplifier or a rewrite. Never add it to an allow list.

```sh
cmake -S . -B build -G Ninja && cmake --build build
ctest --test-dir build -R 'isel_|rec_|x86_' --output-on-failure
```

| Test | What it checks |
| --- | --- |
| `isel_ppu` | each PPU variant against the instruction on random inputs (golden output, `tests/isel/ppu.lisp`) |
| `isel_prove` | the SAT proofs, the bit-blaster against CL, and the refutation of wrong plans |
| `isel_egraph`, `isel_synth` | the e-graph search and the CEGIS search of the PPU plans |
| `rec_enc` | the bytes of each emitter, decoded with `x86-decode` and compared with its plan |
| `rec_diff` | 50 programs, run by `ppu-run` and by `rec-run` from the same state, compared in full |
| `rec_disc` | a game disc, run interpreted and recompiled with the scheduler, to the same state |
| `rec_bench` | the time of the interpreter and of the recompiler (it prints the times) |

## 5. From plan to emitter

- `(ppu-x86-tilings)` gives the cheapest plan for each PPU instruction that it can cover, and its *guards*.
- A plan holds under the base assumptions. `guest-guards` changes each assumption in turn. It keeps the field tests
  that change the writes: `(= rc 0)`, `(/= ra 0)` and others.
- Each case is a *variant* `(cost guards writes assume)`, for example a flag set (`add.`, `bl`) or a register field
  of 0 (`li`, a load with `(RA|0) = 0`). The first variant whose guards hold emits.
- `define-ppu-emitters` (`gen.lisp`) makes a function in the static subset for each plan, which ctil lowers to C:
  `(rec-native/add insn emit)`. It gives `t`, or `nil` when a guard fails.
- With `emit`, it writes the forms of the plan through `x86-emit` and `x86-emit-mem`. With no `emit`, it counts the
  guest registers that the instruction uses.
- The generated code walks the plan tree in post order. `docs/rec.md` gives the code for each kind of node: register
  leaf, constant, immediate, form, memory form, flag pair, carry pair, implicit result.
- `rec-temp` takes the first free scratch register, and `rec-temp-free` frees it after the form reads it.
- The register of the root becomes the guest destination (`rec-gpr-out`). A store has no destination.
- `rec-native` dispatches on the index of `ppu-decode`, so it decodes exactly as the interpreter does.

## 6. The register map

`src/rec/regmap.lisp` and `cmake/recpairs.cmake` derive the register map (`define-auto-regmap`). A change of a role is a change of one line. The checks at
build time keep the roles apart and keep `rsp` out.

| Host | Role |
| --- | --- |
| `r9` | guest memory. The unix resolute maps the 4 GiB effective address space flat. A guest access at `a` is `[r9 + (wrap 32 a)]`. |
| `r10` | the runtime context: the PPU state struct (`src/isa/ppc/state.lisp`) |
| `r11`–`r15` | the hot guest GPRs of the block |
| `xmm0` | a pinned scratch register for forms that need a fixed vector operand |
| `xmm1`–`xmm15` | hot guest vector registers (VMX and FPR). No emitter uses them yet. |
| `rax rcx rdx rsi rdi r8 rbx rbp` | scratch, in this order, dead at the end of each guest instruction. `rax` and `rdi` are also for the call sequence. |

**An assumption to confirm:** the original request named `%r10` as the runtime pointer and also as the first hot
alias (`%r10, %r11, ..., %r15`). The map uses `r10` only as the runtime pointer, and the aliases are `r11`–`r15`.
Ask before you change this.

The translator selects the **hot registers** for each block. Its first pass counts the uses of each guest GPR by
the native instructions of the block. The most used GPRs (two uses at least) get the aliases. The other guest
registers stay in the state struct, at offsets from `r10`.

`src/core/native.lisp` gives two facts that only the lowered C knows. `(slot-offset type slot)` is the byte offset of
a struct slot (`offsetof()`). `(entry-address name)` is the host address of a `define-entry`. In ECL and
`ctil --eval`, which run no machine code, the two give 0.

## 7. Blocks, the code cache and the run loops

- A **block** starts at its address and ends at the first guest instruction that can write `npc` (a change of
  the flow of control). It has 64 instructions at most. An HLE thunk or `sc` only starts a block.
- A block is a function `uint32_t block(ppu *cpu, uint8_t *mem)`. It gives the number of guest instructions that it
  ran. Its entry pushes the callee-saved registers that it uses, sets `r10` and `r9`, and loads the aliases. Its
  exit stores the written aliases and sets `pc` and `npc`.
- An instruction with no native code becomes an **interpreter call** to `rec_step_<index>` (`define-ppu-steps`).
  The block first stores the aliases and sets `pc`. When the call gives true (an exception, or a jump), the block
  returns. Else the block loads the aliases again.
- **The code cache** (`hosts.lisp`, in the unix resolute) is a region of 64 MiB with W^X. A direct-mapped table of
  65536 slots finds a block by guest address. When the region is full, the cache drops all blocks.
- There is no invalidation yet. The cache assumes that guest code does not change after it runs, and `rec-reset`
  drops all blocks.
- ECL and `ctil --eval` cannot run machine code. Their `host-code-run` interprets the guest instructions of the
  block, with the exit rules of the block. That is the reference for the C.
- `(rec-run cpu stop max)` has the same contract as `(ppu-run cpu stop max)`. `(rec-run-one cpu stop max)` runs one
  block or one instruction.
- When `src/sys/ps3/lv2` is in the build, `src/rec` redefines `sched-step` to run a block in the budget of the slice.
  `*rec-enabled*` 0 keeps the interpreter.

## 8. Code generation and run-time concerns

- **Big-endian memory**: guest loads and stores become `MOVBE`, or `MOV` and `BSWAP`. A byte-reversed PPU load
  (`lwbrx`) becomes a plain `MOV`. A vector load needs a byte reversal (`PSHUFB`) for the big-endian lane order of
  xspe.
- **Addresses**: the EAs are 32-bit (modulo 2^32). The unix resolute maps 4 GiB of guest memory at start, so the
  base in `r9` plus the EA is the host address.
- **CR and XER**: they stay in the state struct.
  - A compare sets a CR field with CMP and SETcc for each CR bit, and BT and SETB for SO.
  - The carry forms move XER.CA into CF with BT, then use ADC (with NOT first for the subtract forms). SETB and
    MOVZX get the CA out.
  - The PPU CA means "no borrow", and the x86 CF means "borrow". Thus a subtract-from form inverts the carry.
- **Branches**: `b`, `bl`, `bc`, `bclr`, `bcctr` and their link forms write `npc` (and `lr`, `ctr`) as slot writes.
  A native write of `npc` ends the block, and the block end sets `pc = npc`. HLE thunks (opcode 1) and `sc` go to
  the runtime (`hle-call-index`, `lv2-syscall`).
- **Code that changes itself, and code loads**: a PRX load, an overlay module, or a game that patches code needs
  invalidation. The possible methods are the `icbi` and `sync; isync` sequences, or pages of translated code with
  write protection.
- **Reservations**: no plan covers `lwarx` or `stwcx.`, so they call the interpreter. A possible native form is
  `LOCK CMPXCHG` on the reserved value (value-based, with the ABA problem of the interpreter). Another is a table of
  reservations, if the atomics of the SPU need stronger semantics.
- **Floating point**: the exact PPU semantics (`fpu.lisp` on core's IEEE primitives) are the fallback. A host SSE
  sequence is a valid plan only if it agrees with the PPU semantics on all inputs, NaNs and denormals included.
- **Determinism**: `mftb` reads `host-timebase`. Its reference is a deterministic counter, and the tests need it.

## 9. Status and next steps

`docs/isel.md` gives the list of the covered instructions. At this time, 121 of the 376 PPU instructions have native
variants, and no FPU arithmetic or VMX instruction has one. The covered families are these:

- integer add, subtract, multiply (low, and `mulhd`, `mulhdu`), logic, sign extension, `cntlzd`
- `rlwinm`, `rlwimi`, `rldicl`, `rldicr`, `rldic`, `rldimi`, `slw`, `srw`
- compares into CR fields, and the `rc = 1` variants
- the carry forms (`addic`, `addc`, `adde`, `subfc`, `subfe` and the others)
- branches, CR logic, `mfspr` and `mtspr` of LR, CTR, XER and VRSAVE
- loads and stores (D, X and update forms), `lfd`, `stfd`, `stfiwx`, and `fmr`, `fneg`, `fabs`, `fnabs` as bit
  operations
- `sync`, `eieio`, `isync` and the cache hints (no code).

The next steps (`docs/rec.md` and `docs/isel.md`):

- branches that end blocks natively, and then block chains with no run loop
- `mulhw`, `mulhwu` and the divisions
- the FPU and VMX with exact flags, and xmm operands in the tiles and the emitter (the vector aliases)
- one compare for all SETcc of a CR field (today there is one CMP for each CR bit)
- write back only the aliases that an interpreted instruction reads
- invalidation when the guest writes code (`icbi`, stores into translated pages).

## 10. Rules

- Change the *description* (PPU or x86 semantics, a rewrite, a cost), and let the matcher find the plan. Do not
  add selections that you write by hand.
- Keep the PPU semantics in the canonical core forms (`wrap`, `sext`, `carry-out`, `add-overflow`, `rotl`, `ldb`).
  Use one form for one meaning. A new form for a meaning that already has one hides matches.
- If ctil is too slow or too large on a table of the matcher, make a minimal repro and fix ctil. Do not make the
  tables smaller, and do not inline macros.
- Each new plan must be in the output of `tests/isel/ppu.lisp`, and the prover must prove it (`isel_prove`).
