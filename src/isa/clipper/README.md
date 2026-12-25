# src/isa/clipper — the CLIPPER C100 and C300

One description of the CLIPPER's instructions ([DS100], [IS85]), a guest and a host. The package is
ISA.CLIPPER, and the ISA is `clipper`.

## The machine

- 16 registers of 32 bits for the user mode, and 16 for the supervisor mode. SSW's U bit selects
  the file, and `clipper-set-mode` exchanges the two when U changes. 8 FP registers of 64 bits.
- A single in an FP register has its own layout ([DS100] p.11): the sign at 63, the 8-bit exponent
  at 59-52, and the fraction at 51-29. It is not the IEEE single in the low 32 bits. MAME's layout
  differs (see the choices).
- An instruction is 1 to 4 parcels of 16 bits, little-endian. The decoded word holds 4 parcels, and
  the first parcel is in bits 63-48. The length comes from the first 12 bits of the first parcel.
  `*clipper-lengths*` gives it, and its values are made from the rows.
- Nine address modes ([DS100] table 2): relative, and the AM field's 1, 3, 6, 9, A, B, D and E.
  DEFCLIP-MEM makes the nine rows of each instruction with a memory operand.
- Memory is core's flat little-endian byte space. The CAMMUs (translation, caches, protection,
  the C300's alignment trap) are parts of a machine.

## The table: typed, with the modes made by a macro

`sem.lisp` holds table 5 of [DS100] (255 rows after the expansion of the modes). Each row is
checked against its page in [IS85]. No generator: the two manuals are scans. [IS85] has no text
layer, and the text tables of [DS100] are garbled. The only machine-readable table is MAME's
disassembler, which is a switch statement, not data. The modes and the lengths are made from one
list each (`*clipper-modes*`, `define-clipper-lengths`), so no code is typed twice.

## Models

The C100 and the C300 have the same codes ([DS300] table 5 = [DS100] table 5). The C300 adds three
things:

- the big-endian mode, which a pin selects;
- the alignment trap, which the CAMMU's ATE bit enables;
- the SSW's ID field, which is hardwired.

Here the PSW's BIG bit is 0 and the ID is 0, so one ISA describes both chips. **Refused**: the
big-endian mode. [CACM89] p.202 says that the C300 changes the order of the parcels and of the
halves of a doubleword. No source says how it places a 32-bit immediate or displacement.
**Refused**: the C400. Only papers describe it ([MICRO91], [C400S]): 16 FP registers, LOADD2 and
a delayed compare-and-branch, with no encodings.

## Choices (where the sources disagree or say nothing)

1. A single in an FP register: the layout of [DS100] p.11. MAME keeps the IEEE bits in the low
   word.
2. TSTS sets bit 31 of the word ([IS85] 2-116, MAME). [DS100] table 5 says "wa <- 1".
3. RETI reads PSW at +0, SSW at +4 and PC at +8 ([DS100] figure 13, MAME). [IS85] 2-86 says that
   the SSW is first.
4. CALLS takes the low 7 bits of its byte ([DS100] p.33, MAME). Table 5 says bits 7-0.
5. MOVWP to the SSW does not change the condition codes (MAME). [IS85] 2-64 can be read as "N
   cleared".
6. The FP flags accumulate (MAME). [IS85]'s flag columns can be read as "set from this result".
7. The tininess of an FP underflow is detected before rounding. [DS100] p.36 says so only for a
   trapped underflow.
8. The default NaN has sign 0 *(unverified)*. [DS100] p.35 gives "all ones in the fraction and
   exponent fields" and no sign.
9. A shift count outside -31..31 (or -63..63 for a pair): a logical shift then gives 0, an
   arithmetic right shift gives the sign, and a rotate takes the count modulo the width. The
   sources do not say.
10. DIVW and MODW of -2^31 by -1: V is set. DIVW gives the wrapped quotient (-2^31) and MODW gives
    0. The sources do not say.
11. A word conversion of a NaN, an infinity or a value out of range: "undefined" ([IS85]). Here it
    is core's saturated value, with FI.
12. FP register numbers 8-15 in an operand field: no row, so the illegal operation trap. A load
    or store of F8-F15: the same trap.
13. An enabled FP trap: the result is the IEEE default result, the flags are set, and `:float` is
    raised. **Refused**: the wrapped exponent that [DS100] p.36 gives for a trapped overflow or
    underflow, and LOADFS, which reads the state of the last FP trap (`:refused`).
14. **Refused**: BF* (`:refused`). [DS100] table 6B names "floating ANY exception" and "floating
    BAD result", but no source says which flags they test. MAME marks its own choice as
    "guesswork".

## As a host

- `src/isel/clipper.lisp` makes the tiles from the semantics, with the builder that all DEFINSN
  hosts share (INSN-TILE). The PSW write of an instruction that sets flags is not its result: the
  tile clobbers `:psw`. An instruction that reads a flag (ADDWC, SUBWC, B*) is no tile.
- 90 tiles: the integer operations, the loads and stores in the modes without the PC, and the
  shifts and rotates of one word. The FP operations are no tiles yet: they write the FP flags
  through a call and can trap. The instructions with two results (MULWX, the pairs) are no tiles.
- The cost of a tile is its length in parcels. [DS100] gives cycle counts only in the scanned
  table, which is not typed here.
- **Refused**: a kit binary with `XSPE_HOST=clipper`. No C compiler in the build targets the
  CLIPPER, and src/rec has no back end for it.

## Files

- `state.lisp`: the state, the registers (PSW, SSW, dual CAMMU registers, I-TLB/D-TLB), the exceptions, `clipper-set-mode`.
- `mmu.lisp`: dual I-CAMMU and D-CAMMU 2-level page-table walk, 64-set x 2-way LRU TLBs, 4-bit PL protection table, CAMMU register interface, and system-mode load/store/fetch helpers.
- `ops.lisp`: DEFCLIP, DEFCLIP-MEM and the modes, the length table.
- `sem.lisp`: the rows and their semantics, including privileged macro instructions (`movus`, `movsu`, `saveur`, `restur`, `reti`, `wait`, and `movs2c`/`movc2s` *(C400 encoding unverified)*).
- `exec.lisp`: the executor, the step, `clipper-run`, `clipper-intrap` (the trap sequence).
- `sys.lisp`: Page-0 trap and interrupt vector table (`#x0000..#x0FFF`), NMI and 16-level x 16-number prioritized IRQ dispatch, `clipper-reset-sys`, `clipper-step-sys`, and `clipper-run-sys`.
- `asm.lisp`: an assembler at transpile time, for the tests.

## Tests (tests/isa/clipper)

- `clipper_sem`: 66 checks. The encodings come from [DS100] figure 12 and table 2, and [IS85] 1-6
  gives STORW R8,4(R15). The other checks are the worked examples of [IS85]: 2-15, the shifts of
  2-87 to 2-103, CMPC 2-20, the logic of 2-13, 2-76, 2-79 and 2-119, and MODW 2-52. The FP checks
  cover the NaN rules, a divide by zero, the conversions, SCALBD and a trap.
- `clipper_prog`, `lower_clipper`: our program (a loop, CALL and RET, DIVW, CMPC, doubles),
  evaluated and lowered to C.
- `clipper_host`: the tiles. Each instruction with one result is covered and checked on random
  inputs. Our program of 14 instructions is covered, encoded from the tiles, and run on the model.

## Sources

The keys are in docs/refs.md, "CLIPPER": [DS100], [IS85], [DS300], [CACM89], [MICRO91], [C400S],
[MAME-CLIPPER].
