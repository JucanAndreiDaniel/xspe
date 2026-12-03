# The recompiler

`src/rec` (package `REC`) turns guest code into x86-64 machine code at run
time; its first guest is the PowerPC (the PS3's PPU). Nobody wrote a translation rule for it: the emitters are made at build
time from the isel plans ([isel.md](isel.md)), and an instruction without a
plan calls the interpreter. So coverage only changes speed, never results.

| File | What |
|---|---|
| `regmap.lisp` | the register map mechanism: `define-regmap` installs a guest's table, checks it at build time (the roles guests share must agree), makes the run-time tables; `guest-context`, what the emitter reads of a guest from its declarations |
| `ppcx86m.lisp` | the PowerPC guest's table (the first half of the pair's glue: before `emit.lisp`) |
| `hosts.lisp` | the code cache as host interfaces (`host-code-reset`, `host-code-commit`) |
| `emit.lisp` | placing guest registers in host registers; trampolines; interpreter calls |
| `vec.lisp` | 128-bit operands: XMM temporaries, the block's constant pool |
| `space.lisp` | a guest's declared memory space: its accesses, its write hook after a store |
| `gen.lisp` | `gen-emitter`: a run-time emitter from an isel plan |
| `block.lisp` | the block table, keyed by address |
| `lcode.lisp` | `define-local-code`: the block table of a guest whose code lives in a writable memory of its own (the SPU's local store), blocks found by their words |
| `guest.lisp` | `define-rec-guest`: a guest's interface (its emitters, block ends and hooks, interpreter entries, translator and lookup) made from its declarations, one form a guest |
| `place.lisp` | `define-place-prices`, `define-placement`: each instruction's price on the CPU host and on the GPU, and a program priced whole to choose where it runs |
| `ppcx86.lisp` | the PowerPC guest's glue (it makes `REC` use `ISA.PPC`): its `define-rec-guest`, its fetch, the `rec_step` entry, `host-code-run`, `rec-run`, `rec-run-one`, the scheduler's step |

Everything but `<guest>x86m.lisp` and `<guest>x86.lisp` (a pair's glue,
loaded by `src/rec/files.cmake` for a build with that guest and host) is
guest-neutral, and several guests share a build (the PS3's PPU and SPU).
A guest declares two things:

* its register map, `(define-regmap :ppu (...) :state ppu)` in its
  `<guest>x86m.lisp`, before the emitter. The roles the trampolines use
  (`:membase`, `:context`, `:scratch`, `:vec-scratch`) are the same for every
  guest of a build, and a map that differs there is refused with both; the
  aliases are each guest's own;
* itself, `(define-rec-guest :ppu :isa ppu :prefix rec ...)` in its glue
  (`guest.lisp`): its emitters from its plans, its block ends and hooks, an
  interpreter entry per instruction (C name `<prefix>_step_<index>`), its
  translator and lookup, all named from the prefix (the PPU's is `rec`:
  `rec-native`, `rec-translate`, `rec_step_<index>`). The state slots its
  emitters read and write are its own (`rec-state-off` and `rec-state-width`
  resolved against its state, isel's `guest-slots`).
  `(define-rec-emitters guest :isa :prefix :decode :plans)` makes the
  emitter context and the emitters alone, for a test that writes its
  blocks itself (`tests/rec/spuglue.lisp`).

What the emitter needs of a guest comes from its declarations
(`guest-context`): its GPR file (DEFREGS `:role :gpr`: where, how wide, and
how many of them host registers may hold, none for a file wider than 64
bits), its file named FPR if it has one, its pc and npc (DEFCONTROL: the
slots of its `:pc` and `:npc` places, as wide as the smallest unsigned of
`:addr-width` bits), the size of its instructions and its aliases. A
translator sets them as the emitter's context (`<prefix>-begin`) before its
first byte; the arrays of that context are sized for the largest guest of
the build. Its run loops and its `host-code-run` (whose state type is its
own; the C takes a `void *`) stay in its glue.

Another CPU host needs its own versions of the x86-specific parts
(`regmap.lisp`, `emit.lisp`, `gen.lisp`); [isa.md](isa.md), "As a host",
lists the interface they implement.

Translating guest code block by block into a code cache, with a fallback
to the interpreter, is the classic dynamic binary translator design
[QEMU05]; what differs here is that the emitters are derived from the isel
plans ([isel.md](isel.md), [refs.md](refs.md)).

## From plan to emitter

`(ppu-x86-tilings)` gives, for each PPU instruction it can cover, the
cheapest plan of x86-64 forms (priced by the build's cost model, verified
against the PPU semantics on random inputs) and its *guards*: the tests on
the instruction's fields under which the plan holds. The plans assume
`rc = oe = 0` and nonzero, distinct register fields; `guest-guards` changes each
assumption in turn and keeps the ones that change what the instruction
writes, giving `(= rc 0)`, `(/= ra 0)` and so on.

`define-rec-guest` turns each plan into a static-subset function with
`gen-emitter` (`gen.lisp`), lowered by ctil to C:

```lisp
(rec-native/add insn emit)   ; -> t, or nil when a guard fails
```

With `emit` it writes the plan's forms for the decoded instruction through
`x86-emit` / `x86-emit-mem` (the encoder generated from the SDM); without, it
counts the guest registers the instruction would use. A plan is a tree; the
generated code walks it in post order:

| Plan node | Code |
|---|---|
| guest register leaf | `(rec-gpr-in ra)`: its alias, or a scratch register loaded from the state |
| 64-bit constant leaf | `(rec-const-in v)`: `MOV r64, imm64` into a scratch register |
| immediate leaf | the value, as the form's immediate |
| form | `(rec-dest want rwin o1 o2)` picks the result register, then the form is emitted with each operand in its encoding role (reg, r/m, vvvv, imm) |
| memory form | the r/m is `[r9 + addr]`, the address register a child |
| flags pair `(:cc producer consumer)` | the producer (CMP, TEST, BT) on the first two children, then SETcc and MOVZX r32, r/m8, or CMOVcc into a copy of `dest` (`rec-dest-cmov`: the copy is a move, which keeps the flags) |
| carry pair `(:cf producer consumer)`, `(:cfout ...)`, `(:ofout ...)` | the producer (BT, CMP) on the first two children sets CF, then the consumer's destination is copied in (a move keeps the flags) and the consumer (ADC, SBB) runs; `:cfout` and `:ofout` are its carry out or overflow, SETB or SETO then MOVZX r32, r/m8 |
| one form's flag `(:cfout1 form)`, `(:ofout1 form)` | the form (ADD, SUB, CMP ...) on the children, its destination a scratch copy, then SETB or SETO and MOVZX r32, r/m8: the carry or the overflow as a value |
| implicit result `(:out form result)` | a one-operand MUL or IMUL r/m64: `rec-mul-high` puts one operand in RAX (either way round), pushes and pops the temporaries the instruction holds in RAX and RDX, and moves RDX (the high half) or RAX out; the plan counts the two registers it passes over |

A form's operands are computed in order and each holds its scratch register
until the form has read it; then it is free again (`rec-temp-free`), and
`rec-temp` takes the first free one. So an instruction takes at most the
most registers its plans hold at once (`plan-temps`, `writes-temps`: every
write's result is held until the commits), not one per node: a compare
into a CR field (four CMP + SETcc, the field put in CR) takes 5 of the 8,
where counting one per node made it 27, and it was never emitted.

A node kind or a leaf the emitter has no code for (a register no slot
names) stops the build: it is never emitted as the form it names.

**128-bit operands** (`vec.lisp`). An operand of isel's kind `:v128` is in
an XMM register, the result of a form of that kind too; each class has its
own temporaries (`plan-temps` counts them apart, the XMM ones are the map's
`:vec-scratch`).

| Plan node | Code |
|---|---|
| 128-bit guest register leaf | `(rec-vec-in g)`: an XMM temporary, MOVDQU from the state |
| 128-bit state slot leaf | `(rec-vstate-in off)` |
| static 128-bit leaf (an immediate splatted over the lanes) | `(rec-vconst-in hi lo)`: MOVDQU xmm, [rip + d] from the block's constant pool |
| form with an XMM result | `(rec-vdest want rwin o1 o2)`, then the form: PADDD, PAND, EXTRACTPS into a general register |
| 128-bit target | `(rec-vec-out g r)`, `(rec-vstate-out off r)`: MOVDQU to the state |

A 128-bit guest register is read from the state and written back by each
instruction: none is kept in an XMM register across instructions yet (the
map's `:vec-alias`). The pool is data of the block: `rec-emit-end` writes
it after the last instruction (`rec-pool-flush`: 16 bytes a value at a
16-byte boundary, a value used twice there once) and sets each load's
displacement; an instruction's plans may load two (`variant-fits-p`), so a
block of 64 never fills its 128.

**A declared space** (`space.lisp`). A guest whose `defmem` has a space in
its state says `(define-rec-space spu)` in its glue. A plan's `(:smem
form)` node is then the form with the r/m `[context + the space + addr]`
(`rec-x86-space`): isel proved the access stays inside the space
([isel.md](isel.md)). After an instruction that stored there, once its
writes are in the state, the code calls the space's write hook
(`<state>-mem-wrote`, [norm.md](norm.md)) with the state, the address and
the size, as the interpreter's store does (`rec-space-store-check`, the
fallback's call sequence). A true result says code was written over: the
block is left with that instruction counted and pc = npc = the next one. A
variant stores into the space once at most.

The form's operand list (from the SDM) says which role each plan child has.
Two-address forms (`ADD dest, src` reads `dest`) get their first input copied
into the result register first; `rec-dest` never makes that copy clobber
another input. The root's register becomes the guest destination
(`rec-gpr-out`); a store has none.

`rec-native` dispatches on `ppu-decode`'s index, so it decodes exactly as the
interpreter does.

## Host registers

The PPU's map is the table in `ppcx86m.lisp` (`define-regmap`), so changing a
role is a one-line change; build-time checks keep the roles apart and keep `rsp` out.

| Register | Role |
|---|---|
| `r9` | guest memory: the unix resolute maps the 4 GiB effective address space flat, so its base is a one-level page table; a guest access at `a` is `[r9 + (wrap 32 a)]` |
| `r10` | the runtime context: the PPU state struct (`src/isa/ppc/state.lisp`) |
| `r11`–`r15` | the block's hot guest GPRs |
| `xmm0`–`xmm7` | vector scratch, shared by every guest of a build (128-bit plans take up to eight) |
| `xmm8`–`xmm15` | hot guest vector registers (VMX/FPR; no emitter uses them yet) |
| `rax rcx rdx rsi rdi r8 rbx rbp` | scratch, taken in this order, dead at the end of each guest instruction; `rax` and `rdi` are also the call sequence's |

**Assumption, to confirm:** the request named `%r10` both as the runtime
pointer and as the first of the hot aliases (`%r10, %r11, ..., %r15`). Here
`r10` is only the runtime pointer, and the aliases are `r11`–`r15`.

**Hot registers** are chosen per block: the translator's first pass counts
how often the block's native instructions use each guest GPR, and the most
used ones (two uses at least) get the aliases. A register used once gains
nothing from an alias (its load at block entry costs what the direct load
does), and a block is short, so counting is cheap and fits the block better
than a static choice (`r1`, `r2`, `r3` ...) would. Other guest registers live
in the state struct, addressed off `r10`.

## Blocks and trampolines

A block is the straight run of guest instructions from its address to the
first that may change the flow of control (one that writes `npc`), at most
64, and fewer when its code would not fit: the translator ends it before an
instruction when the code so far, one more instruction at its bound
(`+rec-insn-max-bytes+`, 1024: rec_enc and rec_spuenc print the largest
emitter, 230 and 75 bytes), the block's end and its constant pool would pass
`*rec-code-limit*` (the 16384-byte buffer), or the pool would be full
(`rec-room-p`). An HLE thunk or `sc` only ever starts a block, so a run loop that
dispatches those itself (the scheduler's) sees each one first. A block is a
function `uint32_t block(ppu *cpu, uint8_t *mem)` returning the number of
guest instructions it ran:

```
exit:   [add rsp, 8]; pop ...; ret         <- early exits jump back here
entry:  push the SysV callee-saved registers the block uses; [sub rsp, 8]
        mov r10, rdi; mov r9, rsi
        mov alias, [r10 + gpr]             each hot guest GPR
        ... the guest instructions ...
        mov [r10 + gpr], alias             each alias written
        pc = npc = the next guest address; eax = instructions run
        [add rsp, 8]; pop ...; ret
```

The stack stays 16-byte aligned for calls. An instruction without native code
becomes an **interpreter call**: the aliases written so far are stored, `pc`
is set, `r9` and `r10` are pushed (SysV: they, `r11` and all of `xmm` are
caller-saved), and the instruction's own interpreter entry is called with
the state and the instruction word (`rec_step_<index>`, one per PPU
instruction, made by `define-rec-guest` from the guest's step body;
`rec-step-address` picks it at
translation time). It does what `ppu-step` does with the decoding done
already, and returns true when the block must be left (an exception, or the
instruction went elsewhere than the next one): the block then returns with
that instruction counted. Otherwise the aliases are reloaded, since the
interpreter may have written any guest register. A direct call per
instruction is one the host predicts: going through `ppu-step`'s decoding
switch (an indirect jump) made GTA SA 1.5 times slower (118 against 178 M
instructions/s).

Struct offsets and the addresses of the step entries are host facts only the lowered C
knows: `(slot-offset ppu gpr)` and `(entry-address rec-step/add)`
(`src/core/native.lisp`) lower to `offsetof()` and to the entry's address; a
Lisp running the description, which runs no machine code, gets 0.

## The code cache

`hosts.lisp` declares it; the unix resolute implements it: 256 MiB of
memory with no file behind it (memfd), mapped twice, read-execute where code
runs and read-write where blocks are written, so no page is writable and
executable at once and writing a block never takes a page from a thread that
runs code on it (FreeBSD and Linux amd64); a page takes memory once code is
written to it. Blocks are keyed by guest address
in a hash table of 2^20 slots (open addressing: linear probing from a
multiplicative hash of the word address), which keeps every block of the
region, so a block is translated once until the region is full or the table
half full; then every block is dropped (`rec-reset`), counted in the run's
summary (`code cache full`). Guest code is assumed not to change once run
(there is no invalidation yet).

Why a hash table: a table indexed by address bits gives one slot to every
address at a stride (65536 slots of bits 2..17: 256 KiB), and a game's code
spans tens of MiB, so two blocks that run in turn evict each other and are
translated again each time; the copies then fill the region, which drops
every block. A game translates a few hundred thousand block addresses.

### Code in a guest's own memory

A guest that runs code from a small memory of its own, which DMA, the
system and the guest's stores rewrite while it runs (the SPU: the SPURS
kernel loads one job after another at the same local store address), gets
another table, made by `(define-local-code isa :instances N :fetch fn
:mem-type type)` (`lcode.lisp`; the memory's size and word from the ISA's
`defcontrol`):

* a block is keyed by its *instance* (which copy of the memory: one SPU of
  the HLE's pool, named by the run loop, so nothing is added to the guest's
  state struct, which save states hold by size) and its address, and kept
  with its words. It is found where the memory holds the same words,
  compared word by word: no hash, so two jobs never share code by a
  collision. Its words decide where it ends, so equal words are the same
  block: a job loaded again, or in another SPU, is not translated again;
* each instance has an **epoch** and a fast table (address to block, with
  the epoch the block was checked in): a hit in the current epoch costs no
  compare. Epoch values only grow;
* each instance has a mask of its **code pages** (the memory in 64 pages:
  4 KiB of the local store) holding a block checked in its current epoch.
  A write that touches one starts a new epoch with an empty mask, and each
  block is compared again when next entered (found again unless the write
  changed it); a write elsewhere costs nothing.

Writes are told with their range. Outside a run, the system's writers
(the HLE's job loader) call `(lcode-wrote instance addr nbytes)`. The
guest's own writes come through its ISA's write hook (the SPU's
`spu-mem-wrote`, the hook `defmem` gives its space, called by every LS
store and DMA into the LS) as
`(lcode-written addr nbytes)`, which counts for the instance the run loop
armed (`*lcode-current*`) and sets `*lcode-leave*` on a hit: the block that
wrote leaves after the write, so the rest of a block changed under it does
not run. With `*lcode-check*` 1 every entry compares the block's words, and
a block whose memory changed with no write told is said with its instance
and address and counted (`*lcode-stale*`): a writer the table was not told
of, found by the lockstep harness. The code is in the region the PPU's
blocks use: `rec-reset` (a full region, a loaded state) moves
`*rec-generation*`, and the table drops its blocks with it.

`rec_lcode` runs the table on SPU local stores: a job translated once and
found in another SPU, rewritten in place (found again), another job over it
(translated) and the first back (found), the SPU's own store into its code
(the block leaves), a write not told (stale in the fast table, said in
check mode), and `rec-reset`.

### The SPU

The SPU's glue (`spux86m.lisp`, `spux86.lisp`) declares it
`(define-rec-guest :spu ... :table :local)`: its blocks are in the local
code table (`define-local-code isa.spu::spu`, one instance per local
store, refused at build time when the HLE's SPU pool is larger), its
own writes reach the table through the local store's write hook
(`spu-mem-wrote`), its block ends come from its semantics (a write of npc,
or a call into the machine: a channel, a stop, a halt). An instruction
isel covers on the x86-64 table (`isel:spu-x86-tilings`) is emitted from
its plan, its 128-bit registers in XMM temporaries (`vec.lisp`) and its
local store through the declared space (`(define-rec-space isa.spu::spu)`,
`space.lisp`: a native store calls `spu-mem-wrote`, and a hit on a code
page leaves the block); every other one is a direct call of its
interpreter entry (`spu_rec_step_<index>`). The runs count how many of
their instructions ran natively (`*lcode-ran-native*`). `(spu-rec-run cpu inst limit)` is `spu-run`'s
contract with blocks. With `*spu-rec-lockstep*` 1 every block is checked
against the interpreter run from the same state, every slot of the state
compared (`define-state-mirror`, src/core/host.lisp), a difference said
with its SPU and block and counted. A block that ends by a call into the
machine is checked up to the call: the interpreter's state before it
against the state the call's entry began from, and the entry and word
the call was given against the word there. The call runs once (what the
MFC does reaches main memory, which a second run would see changed: a
putllc over the line the first one wrote fails). When the PS3's HLE is in
the build its pool runs a slot's SPU
through `spu-rec-run` (`spu-exec-slice`) and tells the table of its writes
(`spu-ls-changed`).

`rec_spudiff` runs SPU programs interpreted and recompiled from the same
state and compares every slot after each, in lockstep: a loop with a call,
halts and an invalid word, DMA with a channel stall and its resume, a store
into its own block (the block leaves, the new word runs), a block that
rewrites itself, an atomic update (getllar, putllc), a block across the
local store's end, two jobs in turn at one address in two SPUs, and a
budget ending inside a block; then the emitter's guest context after the
SPU's blocks and after a PPU block.

### Where a program runs

The SPU has two hosts: x86-64 (src/isel's `:x86` table) and SPIR-V
(`spuspv.lisp`'s coverings). The maintainer's choice: match a whole
program on both, price both with the cost models, take the cheaper
(`place.lisp`).

* `(define-place-prices isa :x86 plans :spv coverings)` makes two tables
  by instruction index, at build time. On the CPU host an instruction costs
  its plan's first variant (the base assumptions), or, without a plan, an
  interpreter call: the sequence `rec-emit-fallback` writes, decoded and
  priced form by form along the path that stays in the block (push and
  pop priced as a store and a load, call as a branch), plus the dearest
  operation of its semantics (`cost-sem-entry`). On the GPU it costs its covering, or has no price.
* `(define-placement isa :decode fn)` prices a program at run time. A
  program is what an instance runs from where its code was loaded
  (`place-open`) to where it ends (`place-close`); its blocks are added as
  they are entered (`place-block`), each once. Per instance, at the job
  chain's parallelism N: the CPU host's price is the sum of its x86 prices;
  the GPU's is (D + K x the sum of its SPIR-V prices x ceil(N / W)) / N,
  plus the window, with W the GPU model's warp, K the CPU units a GPU unit
  costs on this build's machines (`+place-k-ppm+`, in millionths), D a
  dispatch (`+place-dispatch-units+`) and the window the part of the local
  store the program touched (its code's pages and the pages written while
  it ran, `lcode.lisp`'s `*lcode-touched*`) taken to the GPU and back
  (`+place-window-units+` for 256 KiB). K, D and the window's cost are
  measured once per GPU by `tools/placecal` (`placecal.c`, `fadd.comp`,
  `empty.comp`; built and run by hand, headless); `place.lisp` holds an RX
  6700 XT's against a 5.168 GHz core: K 0.02568, D 64.0 us, the window
  1266 us. An instruction with no GPU price keeps the program on the CPU
  and is named; the stop or return that ended the program is the shader's
  end, at no cost.
* The choice and both prices are said once per program
  (`place: program at 04C00, 281 instructions in 1 blocks: x86 ..., gpu ...
  per instance at 4096 (K ... ppm, dispatch ..., a window of ... bytes ...;
  measured on an RX 6700 XT): ...`).
  The CPU host's code runs either way:
  there is no GPU runner for SPU programs yet, and when the GPU was cheaper
  the line says so.

`rec_place` prints both tables for the SPU and prices programs: a byte
loop (not on the GPU, its first load named), lane maps at 1 and at 4096
instances and a long one (x86 every time: a window of one 4 KiB page costs
each instance more than the program), said once over two runs, one with
16 KiB of input written while it runs (a window of 24 KiB: two code pages
and four of data), one with a
stop inside, and one whose x86 price is set high (the GPU's side of the
choice, said).

ECL and `ctil --eval` cannot run machine code, so the reference
implementation of `host-code-run` interprets the guest instructions the block
was made from, with the block's exit rules. That is what the code must do,
and it is the reference the C, whose blocks are real x86-64, is checked
against (golden output, and ECL under `XSPE_ECL_ORACLE`).

## Several threads

The host mode of the thread machinery (`src/sched`) runs guest threads on
host threads, so blocks are looked up, translated and run by several at once:

* A lookup reads the table with no lock. A miss takes the translation lock
  (`rec-lock`; the waits are counted in `*rec-lock-waits*`, in the run's
  summary when there are any), looks again, since another thread may have
  just made the block, and translates: the emitter's state and the region are
  the lock's.
* A block goes in with its tag stored last (`host-rec-tag-set`, a release)
  and is found by its tag read first (`host-rec-tag`, an acquire), so a thread
  that finds a tag finds the block's entry, length and mask whole.
* The run counters (`rec-entered`, `rec-ran`, `rec-ran-native`) are each host
  thread's own (`host-rec-count-add`) and summed when read, exact once the
  threads stopped.
* `rec-reset` reuses the region: it runs only while no other thread runs a
  block or looks one up.

`rec_threads` runs one program of 200 blocks on four host threads at once
(`tests/rec/threads.lisp`, its threads in `threads.c`): each ends as the
interpreter does, every block is translated once, and the counters add up.

## Links between blocks

A guest whose `define-rec-guest` says `:chain t` (the PPU) links its blocks:
a block's normal end goes straight on to the next block, without returning
to the run loop, when it is known. The code region is never writable and
executable at once, so no jump is patched: each block has a **cell**, data in
the unix resolute (`host-code-link`: the next block's entry, its guest
address, its length), and its normal end reads it:

```
        pc = npc = the next guest address (or npc after a native branch)
        total += n; left -= n                        the chain record
        rax = cell.entry; if 0, return
        if left < cell.len, return                   the budget stays exact
        if pc != cell.pc, return                     a branch may go elsewhere
        rdi = r10; rsi = r9; [add rsp, 8]; pop ...
        jmp rax                                      its entry, as a call would
return: record the cell; eax = 0; jmp exit
exit:   eax += total; [add rsp, 8]; pop ...; ret
```

so a run returns every instruction it ran. `host-code-run-chain` sets the
record (no instructions, `left` the budget); the run loop, `rec-run-one`,
fills the cell of the exit a run returned from with the block the next run
starts with, when it starts at the pc that run left and no drop came between
(`*rec-gen*`), and never with a block that starts with an HLE thunk or `sc`.
A drop takes every link with it: cells are given out again from 0, each
emptied as it is given. With a `stop` the run loop gives only the first
block's length, so nothing past it runs.

What the scheduler checks between two blocks (`sched-slice`) holds inside a
chain: its budget, cut at the next timer event, is `left`; a thread switch,
a stop or an HLE stop come only from thunks and `sc`, which the loop
dispatches itself, or from an exception, which leaves its block early (an
early exit never links); a watch (`--watch`) turns the recompiler off. The
time base (`mftb`) reads the host's clock, in `--deterministic` runs too: a
hole in determinism from before, which links do not change. A fault inside a
chain leaves pc on the instruction that faulted, and the scheduler's step
takes the fault report's word from there. PPU code written over after it ran
is still not seen (no invalidation, as above): links change nothing there.

## Running

* `(rec-run cpu stop max)` is a drop-in for `(ppu-run cpu stop max)` with the
  same contract. It enters a block only when `stop` is not inside it and the
  block fits in what is left of `max`, and steps the interpreter otherwise.
* `(rec-run-one cpu stop max)` runs one block, and the blocks its exits link
  to while they fit in `max` and there is no `stop`, or, when the block would
  pass `stop` or `max`, steps the interpreter through the block's
  instructions up to them (the block at each next address reaches at least as
  far as this one, so none of them would fit, and none is translated).
* The HLE scheduler's `sched-slice` runs ordinary instructions through
  `sched-step` (`src/sys/ps3/lv2/sched.lisp`: one `ppu-step`). When `src/sys/ps3/lv2` is in the
  build, `src/rec` redefines it to run a block within the slice's budget;
  `*rec-enabled*` 0 keeps the interpreter.

## Coverage

93 of the 376 PPU instructions have native variants (docs/isel.md has the
list). `(rec-native insn emit)` tries the instruction's variants in order;
the first whose guards hold emits. A variant's writes are computed first
(stores last), then committed in program order: GPRs to their aliases or the
state, slots with `rec-state-out`. A write whose plan is, under a static
test, the target's own value is not emitted (mtspr). A native write of
`npc` (a branch, which ends its block) makes the block's end set pc = npc.

Each block keeps a mask of its native instructions, so the run counts the
instructions blocks ran and how many ran natively (the kit's summary:
`run: instructions in blocks N, native M`).

## Tests

| Test | What |
|---|---|
| `rec_enc` | each emitter's bytes decoded with `x86-decode` and compared with its plan (the plan's forms in order, only moves between), with and without hot registers, aliased operands, the guards, the trampolines (golden output) |
| `rec_diff` | 50 programs (two written, 48 random: covered instructions with random fields, `rc`/`oe` set at times, other integer instructions, loads and stores around `r31`, forward branches, `sc`) run by `ppu-run` and by `rec-run` from the same state, compared in full (GPRs, FPRs, VRs, CR, XER, LR, CTR, pc, npc, the exception, the data), also with budgets and stops inside blocks; then with links (no stop): each program run twice, the second time through the cells the first filled, the stride loop at every budget from 1 to 80, code rewritten and dropped after its blocks were linked, and a fault in a chain's second block; the C (real x86-64) against golden output (and ECL under the oracle) |
| `rec_spuvec` | the recompiler's core with a test's own SPU glue (`define-rec-emitters`): each of the 47 SPU instructions isel covers, emitted from its plan as a block and run on 3 random states against the interpreter's step (128 registers, pc, FPSCR, the local store), 6 mutants that must differ, and a store through the space with its hook call (heard once with the address and 16 bytes; a true result leaves the block before the next instruction) |
| `rec_spuenc` | the same emitters' bytes decoded and compared with their plans' forms, a mutant the comparison rejects, the pool's bytes and displacement, the store's hook sequence |
| `rec_disc` | GTA San Andreas booted in the compiled program and run with the scheduler, interpreted and recompiled: both stop at the first HLE function without a body after 1214665 instructions, and reach the same state after 200 M instructions past the stubs (11 threads) |
| `rec_bench` | times the interpreter and the recompiler (prints) |
| `rec_lcode` | the table of code in a guest's own memory on SPU local stores (golden output): jobs over each other, writes told and not told, `rec-reset` |

## Speed

Compiled C (`-O2`, `-march=native`), FreeBSD amd64, an i5-9400 (the `skl`
cost model), the interpreter being the lowered `ppu-step`:

| Run | Before (45 instructions) | Now (93) |
|---|---|---|
| GTA SA, 300 flips, `--no-gpu --deterministic` | 7.0 s, 42.8 fps real | 5.5 s, 55 fps real |
| instructions run in blocks natively (GTA SA) | 40.9% | 62.7% |
| `rec_bench` alu (47 M covered instructions) | x4.28 | x4.15 |
| `rec_bench` sum (1.3 M, loads, a compare and a branch) | x1.68 | x1.51 |

## Next

* branches ending blocks natively (b, bl, blr, bctr; bc needs flags as tile
  operands: CMP/TEST then CMOVcc/Jcc), and then block chaining without the
  run loop;
* instructions with several results (update forms, CR0 with `rc = 1`,
  XER.CA), compares into CR fields;
* rotates and masks, shifts, high multiplies, divisions (isel.md);
* writing back only the aliases an interpreted instruction reads;
* invalidation on guest code writes (`icbi`, stores into translated pages);
* the vector aliases (`xmm8`–`xmm15`) for FPR/VMX plans.
