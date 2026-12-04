# Guest to host translation

The kit's emulators are AOT. Guest code is translated once into host code
and cached. Nobody writes the translation rules by hand. Both sides are
described in the same Lisp vocabulary, and ctil derives the selection.
Guest and host are roles a build gives an ISA (docs/design.md): any ISA of
`src/isa` can play either, and a pair the translators cover has its own
front-end, named `<guest><host>`. The pairs (the PS3's, and RV64's identity pair):

| Guest | Host | Host description | Front-ends |
|---|---|---|---|
| PowerPC (`src/isa/ppc`, the PPU) | x86-64 | `src/isa/x86`, scraped from the Intel SDM, Vol. 2 | `src/isel/ppcx86.lisp`, `src/rec/ppcx86.lisp` |
| SPU (`src/isa/spu`) | SPIR-V (compute) | `src/isa/spirv`, from the SPIR-V grammar plus semantics | `src/isel/spuspv.lisp` |
| RSX (`src/isa/rsx`: methods as effects on the same state) | Vulkan | `src/isa/vk`: commands are instructions, their arguments the operands; semantics are effects on the abstract graphics state (`src/core/gfx.lisp`) | (planned) |
| AArch32: A32, T32, T16 (`src/isa/a32`, the PS Vita's Cortex-A9) | x86-64 | as for the PowerPC | `src/isel/a32x86.lisp`, `a32x86p.lisp` (proofs), `src/rec/a32x86*.lisp` ([rec.md](rec.md), "AArch32") |
| RV64 (`src/isa/rv64`) | RV64 | the same description: the identity pair, showing one ISA in both roles ([isa.md](isa.md)) | `src/isel/rv64.lisp` (the host layer), `src/isel/rv64rv64.lisp` |
| MIPS: the R5900 (`src/isa/mips`, the PS2's EE) and the R3000A (the PS1's CPU) | the R5900 | the same description, another model: R5900 -> R5900 (identity) and R3000A -> R5900 (the PS1's code on the PS2's EE) | `src/isel/mips.lisp` (the host layer, any model), `src/isel/mipsmips.lisp` |
| RSX vertex and fragment programs (`src/isa/rsx/vp.lisp`, `fp.lisp`) | SPIR-V (graphics) | `src/isa/spirv`, the pipeline in `shade.lisp` | `src/isel/rsxspv.lisp`, `rsxspvt.lisp` ([shade.md](shade.md)) |
| PS Vita USSE programs (`src/isa/usse`) | SPIR-V (graphics) | `src/isa/spirv`, the pipeline in `shade.lisp` | `src/isel/ussespv.lisp`, `ussespvt.lisp`, `ussespvx.lisp` ([shade.md](shade.md), "The PS Vita's programs") |

The two CPU pairs are symmetrical. In both, the host ISA is modelled in full:
every host instruction has its encoding and its semantics as a `definsn` body
in the core vocabulary (`docs/lisp.md`). Neither host ISA is ever emulated.
Its description is helper code, there so that ctil can find, for each guest
operation, the cheapest sequence of host operations with the same meaning.

## How the match works (plan)

1. ctil macroexpands each guest instruction's semantics into a canonical
   expression tree over the core forms (`wrap`, `sext`, `ldb`, `vmap`, ...).
2. It does the same for each host instruction, with its operands as
   variables.
3. At build time it tiles the guest trees with host trees (tree pattern
   matching with costs), with algebraic rewrites as needed. The result is an
   emitter per guest instruction: C code that, at run time, writes the host
   instructions for one decoded guest instruction into the code cache.
   Each host form's price comes from the build's cost model
   ([cost.md](cost.md)): `x86-form-cost`, `spv-op-cost`, summed as
   `cost-units`.
4. A guest operation that no tiling covers falls back to a call to its
   lowered semantics function. That is always correct, only slower.

For the match to work, guest and host must spell one meaning the same way.
That is why `src/core` is small and why its forms are canonical.

## Prior work

The method combines known techniques ([refs.md](refs.md)):

* Deriving instruction selectors from declarative descriptions of both
  machines is the approach of Dias and Ramsey [DR10]; encoders and decoders
  from declarative encodings go back to SLED [SLED97].
* Covering an expression tree with costed host tiles is bottom-up rewrite
  tiling [BURS88], solved by dynamic programming [AGT89] as in
  code-generator generators such as iburg [IBURG92] (`cover`, tile.lisp).
* `symexec` is symbolic execution [KING76] of the semantics bodies.
* `defrewrite` identities play the role of Denali's equality axioms
  [DENALI02]; checking each covering against the guest on random inputs
  (`verify-spu`, `verify-ppu`) is the test step of superoptimizers [MASS87]
  [BA06].

## Status

`src/isel` (package `ISEL`) is a generic matcher that names no ISA, and
one front-end per pair:

* `match.lisp`: canonical forms (`canon`, `simp`), immediates lifted out
  of lane maps, unification;
* `tile.lisp`: `cover`, the cheapest covering of an expression by tiles
  (memoised), with rewrites. A cover that met an expression whose own
  cover was under way (a cycle) left out the ways through it, so the memo
  table does not keep it: it is kept only until the cover from the top
  of its memo table ends (`*cover-scratch*`; a cover with another memo
  table, as a lane's body has, is a cover from the top of its own). An
  instruction's plan is then the same whatever
  the search did before it, which the search in workers needs (below). The
  tile set, the costs, what counts as a
  leaf come from the host's table (`define-isel-host`, bound by
  `with-isel-host`: tiles, search tiles, leaf kinds, cost, leaf cost, unify
  hook, bind target, operand view, memory map, emitter; `:x86` in
  x86.lisp, `insn-host` for a DEFINSN host, `:spv-int` and
  `spv-float-host` in spv.lisp), and a guest's accesses to memory are the
  host's by its map (`host-memory-model`);
* `symexec.lisp`: what an instruction writes, by symbolic execution;
* `guest.lisp`: the guest side every pair shares, from the instruction and
  its ISA's declarations: the register and flag fields, the assumed field
  values (and the variants), the writes under them, the guards; and for a
  vector instruction its one write of a map of lanes (`lane-write`,
  `lane-map`: the lane body, its variables, the operands they stand for);
* `host.lisp`: a host written with DEFINSN (MIPS, RV64): its instructions
  that write one register, or memory, as tiles (`insn-tiles`), the operand
  kinds and how a tile sees them (`insn-operand-value`), the cost while it
  has no cost model, one normal form by register width (`width-normal`);
* `spv.lisp`: the SPIR-V host layer: a tile is one SPIR-V operation
  instance on a four-lane vector (uvec4, vec4, bvec4), its lane body from
  the operation's semantics (`spv-tile`); the integer set
  (`spv-int-tiles`) and the float set under a module's float environment
  (`spv-float-tiles`), the GPU cost model's price (`spv-tile-cost`) and
  how a tile sees an operand (`spv-operand-value`), for every guest;
* `spuspv.lisp` (SPU -> SPIR-V): `spu-matches` finds a single SPIR-V
  operation with the same meaning as an SPU instruction; `spu-tilings`
  covers an SPU lane map with several of the integer tiles, cheapest
  first. A pattern variable binds any subtree, which is covered in turn,
  and the memoised cover with the lowest cost wins; `rsxspv.lisp` covers
  the RSX programs' lane maps with the float tiles, `ussespv.lisp` the PS
  Vita's USSE programs' with the float and the integer tiles;
* a host operation undefined for some operands, a tile body
  `(if GUARD (undefined w) DEFINED)` (the SPIR-V shifts at a shift of the
  width or more), covers a guest form that DEFINED matches when GUARD under
  the binding is false for every value (`tile-defined-body`,
  `guard-false-p` in `tile.lisp`: `(>= x n)` with x provably below n, as
  `(logand b 31)` is below 32); otherwise it never matches;
* `ppcx86.lisp` (PowerPC -> x86-64): below;
* `x86vec.lisp` (the x86 host layer's lanes: a lane map covered lane by lane): below;
* `prove.lisp`: every covering proved by SAT (below);
* `verify.lisp`: what every pair checks its plans with: `prove-writes`,
  each write of a plan proved against the guest's at the width its place
  declares (DEFREGS, DEFCONTROL), the plan seen through its host's operand
  view (`x86-operand-value`, `insn-operand-value`); and `verify-plans`, the
  guest instruction and the plans run on random state set through the
  declarations, the whole sampled state compared (`verify-ppu`,
  `verify-mips` and `verify-rv64` call it with what their pair holds);
* `egraph.lisp`: equality saturation over the core primitives and tiling
  over its classes; `ppcx86e.lisp` searches the PPU plans that way and
  compares them with the tree cover's (`isel_egraph`);
* `synth.lisp`: CEGIS over a pair's tiles, for what the covers leave to
  the interpreter; `ppcx86s.lisp` is the PPU's (`isel_synth`). Both are
  the meta work's search ([meta.md](meta.md), "The search"). The x86 layer
  gives the search tiles the recompiler cannot emit yet
  (`x86-search-tiles`: a form reading CF after a flags producer, its carry
  or overflow, a result in an implicit register); the plans the recompiler
  emits (`ppu-x86-search`'s tree cover) never use them;
* `search.lisp`: one search driver for every pair (`search-variants`): a
  pair's front gives an instruction's cases (the field values, the writes
  in the host's terms, the guards), and a strategy plans each write: the
  tree cover (`cover-strategy`, `normal-cover-strategy` for a front already
  in normal form), the e-graph (`egraph-strategy`) or CEGIS
  (`synth-strategy`). `ppu-x86-search` takes the strategy (`ppu-eg-search`
  and `ppu-synth-variants` are its e-graph and CEGIS calls); the MIPS and
  RV64 pairs search through it too;
* `front.lisp`: the generic front of a DEFINSN guest on a host table, from
  its declarations alone ("The generic front", below); the PowerPC, the SPU
  and A64 on x86-64 are its clients (`ppcx86.lisp`, `spux86.lisp`,
  `a64x86.lisp`);
* `pair.lisp`: what a pair is when it declares nothing: a DEFINSN guest on
  a host table (`insn-pair-tilings`, `verify-insn-pair`,
  `prove-insn-pair`: each instruction with one result covered with the
  host's tiles, only those that cannot trap for one that cannot, checked
  and proved), and a lane guest on a SPIR-V table (`lane-tilings`). RV64's
  pair is that plus its report; MIPS's adds its front (a 32-bit guest's
  registers as images, the load in flight); the SPU's and the RSX's give
  their lane maps.

`src/isel/files.cmake` loads the front-ends of the build's pairs.

Neither contains hand-written translations. Immediates become splatted
constant operands, but only where a lane value modulo 2^32 is exact (a
modular context, an unsigned field, or `(sext 32 (wrap 32 imm))`). Operand
order and signedness come out of the unification. A test is read as an
explicit boolean lane for `OpSelect`. Vocabulary identities that change a
form's shape are `defrewrite` rules, such as `carry-out` as a wrapped sum
compared with an operand.

Every covering is **proved** by SAT (`src/isel/prove.lisp`, the pair files
`*p.lisp`; [meta.md](meta.md), "Proofs"): 24 of 24 SPU coverings, 187 of 187
PPU variants (121 instructions), 9 of 9 RV64 ones. The sampling below stays as a secondary check.
Every covering is also **verified** on samples. `tests/isel/tile.lisp` runs the SPU
instruction and the SPIR-V plan (through the SPIR-V semantics) on
pseudo-random registers and immediates, half of them with equal operands,
in ctil (golden output; ECL under `XSPE_ECL_ORACLE`). Today 24 of the 62 32-bit SPU lane maps are covered and
verified:

| SPU | SPIR-V |
|---|---|
| a, ai, sf, sfi | OpIAdd, OpISub (immediate splatted, operands swapped for sf) |
| and, or, xor, andi, ori, xori, iohl | OpBitwise* |
| andc, orc, nand, nor, eqv | OpNot + OpBitwise* |
| ceq, ceqi, cgt, cgti, clgt, clgti | OpIEqual / OpSGreaterThan / OpUGreaterThan + OpSelect |
| bg | OpUGreaterThanEqual + OpSelect |
| cg | OpIAdd + OpULessThan + OpSelect (carry-out rewrite) |

### PowerPC → x86-64 (`ppcx86.lisp`)

`symexec.lisp` runs a semantics body symbolically to find what an instruction
writes, as expressions over what it reads. Variables hold expressions,
`let`/`setq`/`psetq` update them, and register writes and other places are
recorded. A call that may have an effect (a host function such as a guest
memory write) counts as a write, so it is never dropped. A test is folded
when it is constant under the ISA's field assumptions (PPU: `rc` = `oe` = 0,
register fields nonzero and distinct). Otherwise both branches run, and
whatever they leave different becomes unknown, which is harmless for flags
the guest never reads.

`ppcx86.lisp` uses that on both sides. A PPU instruction that writes exactly
one GPR, or guest memory and nothing else, gives the expression to cover. An
x86-64 form with one 64- or 32-bit GPR result (or a memory destination) and
GPR or immediate inputs, run on the selected CPU model and priced by it,
gives a tile. Every value is a register value, so results are `(wrap 64 ...)`
and narrower operands are `(wrap w v)`. A register input binds a subtree only
when that subtree is a 64-bit value, or when the tile uses the input only
modulo 2^64. An immediate binds a constant whose range provably fits it, or
any value when the tile uses it only modulo 2^w (its low w bits). A constant
in a register costs its `MOV r64, imm64`. A normalising simplifier (`simp`:
modular wraps, bit permutations read as the operand or its `bswap`, a byte
swap undone) and a few `defrewrite` identities (`~a + b + 1 = b - a`,
`~a + 1 = -a`) make equal values look equal. Weakly ordered stores (MOVNTI,
MOVDIRI) are never selected: the semantics do not model ordering.

**Memory.** The unix resolute maps guest memory flat at a base (`r9` in
recompiled code, [rec.md](rec.md)), and the host is little-endian, so a guest
access of n bits at `a` is the host's at `[base + (wrap 32 a)]`, byte-swapped:
`guest-memory-model` writes `(mem-read 32 a)` as `(bswap 32 (x86-mem 32 (wrap
32 a)))` and `(mem-write ...)` as `(x86-store ...)`. Each form whose r/m may be
memory also gives a memory tile: a load (the operand's value is `(x86-mem w
addr)`) or a store (the tile's result is the effect `(x86-store w addr v)`),
the address a register operand holding a 32-bit value. The SDM's MOVBE reads
as `(bswap 32 (x86-mem 32 addr))`, so lwz is ADD r32 (the address) and MOVBE.

**Variants and writes.** An instruction is covered under its base assumptions
(`rc = oe = 0`, register fields nonzero and distinct) and under each with one
field changed (a flag set: `add.`, `bl`; a register field 0: `li`, loads with
`(RA|0) = 0`). Each is a *variant* `(cost guards writes assume)`, and the
first whose guards hold is used. `ppu-effects` gives everything a variant
writes, in program order: GPRs `(:gpr f)`, state slots `(:slot s width)`
(`cr xer lr ctr npc vrsave`, read as `(:slot s)` leaves), guest memory
`(:store)`; each is covered on its own. `guest-guards` (`guest.lisp`, every
pair's) changes each assumption in turn and keeps the field tests that change
the writes.

**The normalized places.** The PowerPC declares its registers
(`defregs ppu`, [norm.md](norm.md)), so CANON reads an FPR as `(:rf fpr
n)`, a register as `(:rf cr)` and a field as `(:flag xer ca)`. The pair
names them as before: `(:fpr n)`, `(:slot cr)`, the field's bits of its
slot; the writes of one register's fields are one write of it. A field
read after another field's write sees the register as it was, so CR0's SO
after a CA write is a bit test of XER (per-field liveness).

**Symbolic execution** merges the branches of an undecided test into `(if
test a b)` (a place one branch leaves keeps its old value), treats the
state struct's readers as pure (`*pure-fns*`), sees a read after a write
of the same place as the written value, and drops a branch with a host
call under a test on fields, which becomes a guard (mfspr TB).

**Static choices.** A guest's fields, and `PC` (the instruction's address),
are known when it is translated (`static-p`, tile.lisp). `static-split`
lifts every static test of an expression to its top, as a tree of choices,
simplifying each branch under the test's outcome (a field's bit compared
with something else counts: bc's BO bits pick one of its shapes);
`cover` makes such a choice a plan node `(:static test a b)` that the
emitter decides, and a branch with no cover (nil) a guard.

**The x86 host layer** (`x86.lisp`) makes the tiles: one per form (its
memory variant too), and flag pairs `(:cc producer consumer)`: a form that
only sets flags (CMP, TEST, BT) then SETcc (with MOVZX) or CMOVcc. The
pair's condition (SF /= OF of a subtraction, say) is read as the canonical
comparison of the producer's operands it equals ((< (sext 64 a) (sext 64
b))), found among a few candidates by testing on edge and random operands
(a derivation a prover can redo: the meta work proves coverings by SAT,
`src/isel/prove.lisp`). The unify hook reads an operand's view ((sext 32
imm), (wrap 5 imm), (logand imm 31)) as any constant that fits it; the
alternatives (`vocabulary-alternatives`, tile.lisp: core identities true on
any host, every pair's) are other spellings (n-ary as pairs, `(bit-at x
k)` as `(b2i (= (bit-at x k) 1))`, `dpb` at a static place as mask, shift
and or, a choice on `and`/`or`/`not` as two choices, Book I's rotl32x
masked within the low word as a 32-bit rotate).

`tests/isel/ppu.lisp` checks every variant against the PPU instruction on
random inputs drawn so that its guards hold: the whole state (GPRs, slots,
exceptions, the bytes stored). Today 121 of the 376 PPU instructions have
native variants (the table below is the integer part; no FPU or VMX
instruction is covered yet):

| PPU | x86-64 |
|---|---|
| add, addi, addis, subf, neg, li, lis | ADD r64/imm32, SUB, NEG; a constant: MOV r64, imm64 |
| mulld, mulli, mullw | IMUL (mullw: MOVSXD both inputs, IMUL) |
| and, or, xor, ori, oris, xori, xoris, nand, nor, eqv, andc, orc, andi., andis. | the logic forms, NOT |
| extsb, extsh, extsw, cntlzd | MOVSX, MOVSXD, LZCNT |
| rlwinm, rldicl, rldicr, rldic, rldimi, rlwimi | ROL r/m32 or r/m64, imm8; MOV r64, imm64 (the mask); AND (OR) |
| cmp, cmpi, cmpl, cmpli | CMP + SETcc + MOVZX per CR bit, BT + SETB for SO, shifts, the field put in CR |
| any rc = 1 variant | the same for CR0 |
| b, bl, bc, bcl, bclr, bclrl, bcctr, bcctrl | npc (and lr, ctr) as slot writes: constants, DEC, TEST/BT + CMOVcc |
| crand, cror, crxor | BT + SETcc, the bit put in CR |
| mfspr, mtspr (LR, CTR, XER, VRSAVE) | MOV from or to the state slot |
| loads, stores (D, X, update forms) | ADD r32 (the address), MOVZX / MOVBE / MOV, ADD r64 (the updated base) |
| adde, addme, addze, subfe, subfme, subfze | BT XER.CA into CF, ADC (NOT first for the subtracts); CA out: BT, ADC, SETB, MOVZX, put in XER |
| mulhd, mulhdu | IMUL or MUL r/m64, the operand in RAX, RDX out |
| lfd, stfd (D, X, update forms), stfiwx | the same, the FPR's bits through a GPR: MOVBE r64, m64 then MOV to the state (an FPR is a `(:fpr f)` leaf and target, its double's bits in the state struct) |
| fmr, fneg, fabs, fnabs | MOV; XOR / AND / OR with the sign bit |
| lhz, lha (D, X, update forms) | MOVZX r32, m16; BSWAP r32; SHR (and MOVSX r64, r/m16) |
| slw, srw | MOV r32 (zero extension), SHLX / SHRX r64 with the count register itself (counts 32..63 give 0) |
| addic, addc, subfic, subfc (XER.CA) | the sum, then CMP + SETB / SETBE for the carry, put in XER |
| sync, eieio, isync, dcbt, dcbtst, dcbf, dcbst, icbi, dst, dstst, dss | nothing |

The plans are searched once per build into `<build>/gen/ppcx86pl.lisp`
(`cmake/isplans.cmake`), with the tiles they use (`*x86-plan-tiles*`,
`x86-tile-of`), which the kit's lowering and the tests that run the
build's recompiled code (rec_diff, rec_bench, gamerun_rec_disc) load instead of
searching again (`*ppu-x86-tilings*`): the kit's lowering went from about
87 s to 31-48 s, rec_diff and rec_bench from minutes to 20-30 s.

The searches of the generic front (`guest-search`: the SPU, the PPU, A64)
and of AArch32 (`a32-x86-search`) give the instructions to worker
processes (`worker-map`, `src/core/worker.lisp`; `CTIL_WORKERS`,
[ctil.md](ctil.md)). The build's own searches use `XSPE_CTIL_WORKERS`
workers (by default one for each physical core, at most one for each 2 GiB
of memory). With 1 worker the search
runs in ctil alone, as before; the plans are the same byte for byte with
any count (isel_workers).

The plans become run-time emitters in the PPU recompiler, `src/rec`
([rec.md](rec.md)).

### The generic front (`front.lisp`)

What `ppcx86.lisp` did by hand for the PowerPC, `front.lisp` does for any
guest from `defregs`, `defcontrol`, `defexceptions` and `defmem`
([norm.md](norm.md)): `guest-search isa host` gives each instruction's
variants `(cost guards writes assume)` as before.

| A guest declares | The front makes of it |
|---|---|
| `defregs`: the `:role :gpr` file | `(:reg f)` leaves and `(:gpr f)` targets, at the file's width: 64 bits is a general register (`:i64`), 128 an XMM one (`:v128`) |
| `defregs`: a single register | a slot: `(:slot s)` leaf, `(:slot s width)` target, the width the place's in the state (`:storage` when wider than the register; `defcontrol`'s for npc): a write is the whole place, so it is proved on all of it; its fields are bits of it, their writes one write |
| `defregs`: another file | `(:rf F n)` leaves and targets |
| `defregs`: `:scratch t` | writes dropped |
| `defregs`: `:role :flags` | a slot whose writes a block's liveness may drop (below) |
| `defregs`: `:zero`, and the numbers a body compares a register field with | a variant per special number (PowerPC's `(RA\|0)`, A64's 31), guards `(= rd 31)`, `(/= rd 31)` |
| `defcontrol` | `PC` static, `npc` a slot; the step's `npc = pc + insn-bytes` first, so a branch chooses |
| `defmem` | the flat memory, or a declared space (below) |

A pair passes only what it leaves out: the PowerPC its slots without FPSCR
and VSCR, and its FPRs under the name the recompiler knows (`:fpr-compat`).
State the pair names no leaf for makes the instruction not native.

**A declared space.** A guest's `(wmem-read n a)` (the wide space) and
`(smem-read n a BITS)` (a space of 2^BITS bytes in the state) become the
host's `(x86-smem n (wrap BITS a) SPACE)` and `(x86-sstore ...)`
(`host-memory-model`, the table's `:space-read`, `:space-write`), SPACE
`:wide` or BITS; each x86 form with a memory operand gives a third tile
for it, `(:smem form)`, whose last operand is the space. The prover keeps
each space's bytes apart from the others' and from the flat memory's. The
guest's access to a space of 2^BITS bytes wraps at its end byte by byte;
the host's is `[base + addr]` and does not, so a covering is proved only
where the guest's access stays inside (the SPU's quadwords, at addresses
masked to 16 bytes). The wide space's address is taken to its bits by a
mask (ADD, AND, the access).

**128-bit values.** An x86 form with XMM operands is a tile of kind
`:v128`, priced by the cost model like any other; a value crosses between
the classes only through forms the SDM has (MOVD, MOVQ, PEXTRD, EXTRACTPS,
PINSRD). SIMP writes a lane map's lambda in one spelling (parameters in
order of use, the body wrapped to the lane), so the guest's and the form's
unify; a static value is a 128-bit leaf (a splatted immediate).

**Flags.** A `:role :flags` register (A64's NZCV) is written like any slot,
in a plan of its own. `guest-insn-flag-info` says which of them an
instruction reads, writes and overwrites whole; `block-live-flags` walks a
block backwards; `variant-for-live-flags` drops the writes of the dead
ones: no host form, no cost. One form's carry or overflow as a value is the
tile `(:cfout1 form)`, `(:ofout1 form)` (the form, SETB or SETO, MOVZX).

**A subplan computed once.** The tree cover plans each write as a tree, so
a value two forms read (the sum under each bit of a compare, a mask under
each blend) is in a variant's plans twice. A variant's cost counts it once
(`writes-shared-cost`), its listing names it once, `%n`, in any write that
reads it (`writes-ssa`), and the recompiler computes it once ([rec.md](rec.md)).
Only a value held in a register is shared (operands of kind `:i64` and
`:v128`, leaves too: a guest register or a constant loaded once), and only
where its first occurrence is computed on every path to the later one: not
from inside a static choice's branch to outside it (`walk-shared`, the one
rule the three share). The cover still chooses tile by tile on tree costs:
it does not look for the tiling that shares most.

`isel_spux86` and `isel_a64x86` print the plans, check each on samples,
prove each write and refute mutants. Today 47 of the SPU's 199 instructions
are covered (the lane arithmetic and logic, the immediates, the branches on
a register's word); its loads and stores wait for the byte swap of 128 bits
as one form (PSHUFB with a constant control), its compares and shifts for
their spellings.

### Lane maps on x86-64 (`x86vec.lisp`)

A guest register held whole in an xmm register (the SPU's, its 128 bits as
they are) makes a guest lane map of any width the same map of the xmm
register's lanes. The `:v128` tiles carry their lane bodies (`:lanes`), and
the cover finds a lane map through them: one table, the forms' whole-register
bodies for a whole-register match, their lane bodies for a `vmap`.

**The lane bodies.** An xmm form is a lane map at width W when every W-bit
lane of its result is the same function of its operands' same lane. That
function is read off the form's SDM semantics, not written: `x86-dag-run`
runs the body on symbols as a shared DAG (a form the SDM writes byte by byte,
PCMPEQB, would make SYMEXEC's trees 3^16 nodes), and `x86-lane-field` reads
lane k's bits out of it through dpb chains, vmaps, the logic operations,
choices and the low bits of arithmetic. PADDD (a vmap), PCMPGTD and PMULLD
(written lane by lane) and PMADDWD (two halfword products per lane) are lane
maps; PSHUFD, PSRLDQ and PMOVSXWD (a lane reading another) are not.

**The cover** (`x86-vec-lane-cover`, the `:x86` table's `:lane-cover`,
tile.lisp's hook for a `vmap`): each operand of the vmap is covered whole, the
lane body with the tiles' lane bodies of its width and the core identities of
`x86-lane-alternatives`, and the lane plan is the `:v128` plan doing it on
whole registers: the same forms, a lane known at translation a splatted
constant, an immediate itself. The identities, true on any host: a lane holds
its value modulo 2^W; a shift past the lane is 0 (a logical one) or the sign
(an arithmetic one, the count clamped); an unsigned comparison is the signed
one of the operands with their sign bits flipped; >= and <= are the other
comparison with the outcomes swapped; a 0/1 lane is the all-ones lane shifted
down; a complement is an exclusive or with all ones; a bit field is a shift
and a mask; a narrow sign extension is two shifts, the top half's one; a
rotate is two shifts; a commutative operation's operands either way round.

**A byte gather** (`x86-vec-gather-cover`, the same hook): a 128-bit value
each of whose bytes is a byte of one other value or 0, by a map known at
translation (a 128-bit byte swap: the SPU's big-endian quadword through
the local store), is that value through a tile that gathers bytes by a
constant control. Such a tile is found by its semantics (each result byte
reads the same byte of its control and bytes of its data: PSHUFB), and the
control byte by byte by running its body on candidate bytes, so nothing
names the form. A map that depends on a count known at translation (a
rotate or shift of the quadword by whole bytes, the count a field) is one
map per value of the count, and the control the choice among their
controls: rotqbyi and shlqbyi are one PSHUFB. A byte of the operand from
its width up (`uwidth`) is 0, so a shift right by whole bytes is a gather
too: rotqmbyi is one PSHUFB, its control zeroing the bytes shifted in.
lqa and stqa are (:smem
MOVDQA) and PSHUFB, proved; a
non-temporal store (VMOVNTDQ as MOVNTDQ) is never selected.

**Lanes from their index, registers read by index.** A value built lane by
lane from the lane's index (`vlanes-be`, `vlanes-le`) is, as CANON reads it,
a map over the vector of lane indices, when its body, canonical, is in the
core vocabulary: an ISA's macro that spells core forms (the SPU's
`lane-mask`) is put in, one that reads state no leaf names (the R5900's
`(vf r l)`) keeps the form whole. A map of a constant index vector whose
body reads only fields is a constant of the block's pool: fsmbi's mask. In
a lane map, a lane of a register at the lane's own index is a lane of it; a
lane at another index the lanes compute is a read of the whole register,
which PSHUFB's lane body (read off its SDM body like the others: byte k is 0
or the data's byte at the
control's low bits) covers; a scalar every lane reads alike is splatted by a
broadcast form found by its bytes (VPBROADCASTB ...); a choice between two
lanes is each masked by the test's lane; a bit field compared with a
constant is the masked lane compared. The insertion controls (cbd ... cdx)
and shufb are covered and proved this way. The tree cover repeats a value a
plan uses twice (the splat, a mask): sharing them is open.

**The domain crossing.** A float-domain form (ANDPS, XORPS, EXTRACTPS: the SSE
forms the SDM names for packed or scalar single or double values) between
integer forms costs a bypass cycle (`*x86-domain-bypass-cycles*`), which the
cost models do not list: `x86-cost` adds it where the value is not a float's,
so PAND is taken over ANDPS and PEXTRD over EXTRACTPS.

**The SPU's lane maps** (`tests/isel/spux86l.lisp`): a, ah, ai, ahi, sf, sfh,
sfi, sfhi, cg, bg, the multiplies but mpys, xsbh, xshw, avgb, the logic forms
and their immediates, iohl, selb, the shifts and rotates by an immediate and
the compares (unsigned ones through the sign flip), with the constants (il,
ilh, ilhu, ila), each proved by SAT against what symexec finds the
instruction writes. The identities are proved there and a wrong variant of
several refuted, and five tile mutants (an SDM body changed) must be refuted.
Not covered: the per-lane shifts by a register (shl, rot, rotm, rotma and
their halfword forms: VPSLLVD, VPSRLVD and VPSRAVD are among the SDM's unread
forms), addx, sfx, cgx, bgx, mpys, clz, cntb, xswd, absdb, and the float lanes.

**Float lanes** (`x86-float-tiles`). A float form's SDM body reads MXCSR
(its rounding, DAZ and FTZ) and sets its flags. The kit never changes MXCSR
(docs/float.md), so a recompiled form runs under its reset value: round to
nearest even, no DAZ or FTZ, the exceptions masked. `x86-reset-mxcsr-form`
reads a form's `x86-fp` and `x86-fp-fma` as the core primitive in `:rne`
(the FMA forms' negations as `fneg`), and the sums, differences, products
and fused multiply-adds of xmm operands become `:v128` tiles with their lane
bodies, marked `:finite`: for finite operands such a form is that primitive,
but an infinity or a NaN may give another NaN (x86's NaN rule, its
indefinite NaN). The lane cover binds a `:finite` tile only to binary64
operands `double-facts` shows finite (`x86-finite-bind`), never to a whole
register or a single lane (no facts of a single yet).

A 32-bit lane map computed through binary64 (the SPU's singles: `spu-wide`,
the operation, `spu-narrow`) is covered in 64-bit lanes
(`x86-vec-widened-cover`): each operand's two halves zero-extended by a
gather, the body covered at 64 bits on each, and the low words of both
packed by two gathers and an OR. The float exact cases (docs/float.md) are
among the lane spellings, so a product of widened singles in `:rtz` is the
`:rne` product, a sum in `:rtz` TwoSum's step, and the narrowing's zero
tests and comparisons the integer ones of the patterns
(`fexact-spell-test`). A reader of single precision of a quotient of two
24-bit values toward zero is the reader of the quotient to nearest even
(`fexact-single-read`, docs/float.md), offered for a lane of any width and
in a choice's test: frest's narrowing reads its quotient so, and its plan is
one DIVPD with no step toward zero (113 tiles for 157).

The prover has no IEEE circuits: a float operation is a function of its
operands' bits (one fresh value per application, equal operands giving equal
results, swapped ones too for a sum or a product). What IEEE 754 says of a
NaN in a comparison is a test of the operand's bits, on both sides: two
values are unordered (`funord`) when one is a NaN, and a value equals itself
(`feq` of one operand twice) unless it is one; so the rewrites of `funord`
(tile.lisp) are proved as every axiom is (`isel_egraph`). A host form's result is
free when an operand is not finite, so a plan that may feed an infinity or
a NaN where the guest's does not is refuted; a result `double-facts` shows
finite is constrained so. After a proof, a second question asks whether any
input gives a host float form an operand that is not finite, and the proof
row says the answer: `host float operands finite` is the lemma that every
SPU value reaches the host forms finite (a widened single's exponent 255 is
1151, not 2047), proved by the SAT for all 2^32 values of each lane. The
guest is spelled by the exact cases first, and the row names those it used
(`by the exact cases: exact product`): the proof holds modulo them, and
`isel_fexact` checks each on samples in every mode. A reader of single
precision is blasted as `fexact-single-read` spells it, the quotient with
its LET's variables put in so that it stands where the reader does; the
variable that names such a quotient is blasted only when something reads it
as it is, so a quotient every reader reads the other way is no part of the
question and its row names no step toward zero.

`isel_spux86f` (an hle build: no FPSCR flags) covers and proves fm, fa, fs,
fma, fms, fnms, fceq, fcgt, fcmeq, fcmgt, csflt, cuflt, cflts, cfltu, frest and frsqest, refutes each
estimate's and each word conversion's plan as the other's, and runs each plan on edge operands (exponent 255, results past the
single range, underflow, exponent-0 operands, truncation) with each form's
function of the x86 model (its SDM semantics, MXCSR at its reset value),
against the SPU interpreter; MULPS, ADDPS and SUBPS on the singles as they
are are shown to differ there. The prover meets a guest's lane with its LETs
(a narrowing's double, VMAP's lane variable) where the cover read one tree, and
a sign is cleared or flipped in several spellings (`fabs`, `(wrap 63 d)`, a
mask; `fneg`, an exclusive or). Every fact reads a form through one reader
(`with-fexact-form`): a LET's variable is the form it names, under that form's
own bindings, and a sign is one form however spelled. A fact the names or a
spelling hid would spell the guest otherwise than its plan and refute a plan
that is right (`isel_fexact`, part 5).

A counterexample is run before it refutes (`refute`). A float operation is a
free function in the question the solver gets, so a model may give one a
value IEEE 754 does not. Both sides are blasted again with the model's inputs
as constants: the graph folds them, each float operation is the core's
primitive (the guest's as its description writes it, no exact case), and each
side comes out a constant. The sides differ there: a refutation, its row with
both values. They agree: the counterexample was the model's. In an hle build
the question is then put to 32 sampled inputs, and one where the sides differ
refutes as well; an lle build runs no sample (the maintainer's rule: sampling
for HLE, and on LLE those cases are `unknown`). With no refutation the answer
is `unknown` with the reason ("the counterexample is the model's: both sides
give V") and which of the two applied, the float applications that had no
pair on the other side counted, never a proof. A host float form fed a value that is not
finite is run twice, with the primitive's value and with another: its result
there is any value, so a difference with either refutes. A question with no
float form has an exact model and is not run. `isel_fexact`, part 6.

### MIPS → MIPS (`mips.lisp`, `mipsmips.lisp`)

The host layer makes tiles from any MIPS model's semantics, so the R5900
is a host of the R3000A without rules: a 32-bit guest register lives in a
64-bit host register as its image (sign-extended, which is what the
R5900's 32-bit instructions write), and the guest expression is rewritten
over images (comparisons, sign extensions and bitwise operations of
images are images). Data exceptions (address errors, overflow) are trap
conditions the plan carries and verification checks; the R3000A's load
delay is left to the guest's step: a load's plan is its value
(`mipsmips.lisp`'s header). `isel_mips` verifies 39 R5900 and 16 R3000A
coverings (every instruction with one GPR result or a store that the
models have), 50 samples each. No MIPS cost model, register map or
recompiler yet.

Next:

* the FPU and VMX: native float with exact flags (exact flags only when read,
  as an FPSCR state edge), xmm operands in the tiles and the emitter;
* mulhw and mulhwu (the high words) and the divisions in the recompiler;
  adde ... subfze and mulhd, mulhdu are native (the emitter's carry pairs
  and MUL's and IMUL's RDX);
* sharing a compare's flags among its SETcc (today one CMP per CR bit).
