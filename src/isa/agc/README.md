# src/isa/agc — the Apollo Guidance Computer, Block II

One description of the Block II AGC's instructions ([M9], AGC4 Memo #9, June 1967), a guest and a host.
The package is ISA.AGC, and the ISA is `agc`.

## The machine

- A word is 15 bits in ones' complement: +0 is 00000 and -0 is 77777. A and Q have 16 bits, and the
  16th bit shows an overflow. A store into 15 bits is overflow-corrected (`state.lisp` has the details).
- The registers have addresses: A 0, L 1, Q 2, EB 3, FB 4, Z 5, BB 6, and 7 reads as zero. ZRUPT is 15
  and BRUPT is 17. The editing registers 20-23 (CYR, SR, CYL, EDOP) change a word when it is written.
- B holds the next instruction. Each sequence ends with the fetch of the next word from Z ([M9]'s
  pulses, RAD WB). TC reads its target before it writes Q, so RETURN (TC Q) runs the word in Q and
  leaves Q = 3 ([M9] p.16).
- The memory: erasable 0000-1777 (EB switches 1400-1777), fixed 2000-7777 (FB and the superbank bit
  switch 2000-3777). Fixed banks 44-47 do not exist: a read raises `:absent`.
- The channels are a third address space: 1 is L, 2 is Q, 7 is the superbank bits. The other channels
  are the call effects `agc-ch-in` and `agc-ch-out`.
- The decoder reads 17 bits: RAW (B came from a fetch), the extracode switch, then the word. RELINT,
  INHINT and EXTEND need RAW = 1, so an INDEX sum of 4 is TC 4 ([E2052] 1-30).

## The encodings: typed, not generated

`sem.lisp` holds the 39 rows of [M9] p.34 (the order codes with the quarter and peripheral codes),
checked against the etext of the same pages ([M9PS]). No generator: the sources that are data are
the CC0 HTML table of [VAGC-ALM], which gives the words of the implied-address codes but not the
field layout, and the etext, whose bit table has no licence. 39 rows typed from the memo, with each
checked by an encoding test against [M9]'s octal words, cost less than a generator.

## Choices (where the sources leave the result open)

1. Block I. R-393 describes it well ([R393] chapter 3), but its order codes, its word and its memory
   differ from Block II. **Not described yet**: it would be a second model or a package of its own.
2. A DV whose divisor is smaller than the dividend: "total nonsense", no alarm ([E2052] 1-37). Ours:
   **refused**, it raises `:undefined`. A divisor of +0 or -0 gives the largest magnitude in A
   ([AGCIS32] 32-112); L gets the dividend's high word, as for equal magnitudes (*our choice* for a
   dividend that is not zero).
3. The editing registers edit the corrected word (bit 15 dropped). No source says if the editors see
   the 16th bit of an overflowed A *(unverified)*.
4. DIM of +1 gives -0: DIM0 adds 177776 with the ones' complement adder ([M9PS], MONEX). INCR of 37777
   gives +0 after the overflow correction.
5. Z holds 16 bits, and a fetch uses bits 11-0. EB, FB and BB keep only their bank bits.
6. GOJAM clears the extracode switch, INHINT and the interrupt state ([VAGC]); [M9] gives only
   c(Q) = b(Z) and the start at 4000.
7. EDRUPT is a RUPT to address 0 ([VAGC-ALM]: a secondary source; [M9] says only "for machine
   checkout").
8. The counters 0024-0057 are words of memory here. Their increments and interrupts (TIME1 into
   TIME2, T3RUPT ...) are a part of a machine.

## As a host

- The tiles (`src/isel/agc.lisp`, one `define-fixed-host` of `src/isel/host-acc.lisp`) come from the
  semantics: symbolic execution of each instruction. A tile writes A and nothing else. The calls of the pure helpers and the MCT count are not effects.
- "Set c(K) = b(K), re-editing" is the write `(agc-write cpu k (agc-read cpu k))`. It changes nothing
  outside 0020-0023, so the tile is defined only there: its body is `(if (<= 16 k 19) (undefined)
  ...)`, and the cover takes it only for a known K outside the editing registers.
- Six tiles: CA, CS, AD, MASK, MSU, SU. A channel read is I/O, so READ, RAND, ROR and RXOR are no tiles.
  TS, XCH and the others write memory, Z or L.
- A tile costs its MCT, and 1 more for the EXTEND of an extracode. AGC-PLAN-CODE gives a plan's
  instructions in run order, with the EXTENDs.
- **Refused**: a kit binary with `XSPE_HOST=agc`. ctil lowers to C99, and no C compiler targets the AGC.
  The recompiler needs a code buffer in writable memory, and the AGC runs from fixed (rope) memory.

## Files

- `state.lisp`: the state, the registers, memory and the banks, the editing registers, the channels.
- `sem.lisp`: the table and the semantics (DEFAGC), DV and MP.
- `exec.lisp`: `agc-execute`, `agc-decode`, `agc-step`, `agc-run`, `agc-reset` (GOJAM),
  `agc-interrupt` (RUPT).
- `asm.lisp`: an assembler at transpile time, for the tests.

## Tests (tests/isa/agc)

- `agc_sem`: 87 checks: the encodings against [M9] p.34, the worked examples of [E2052], [AGCIS32] and
  [VAGC-ALM] (CCS, TS of 140000 + 140000, MSU, the DV table, RXOR, AUG), RETURN's Q = 3, INDEX, the
  editing registers, the banks and the superbank, interrupts and GOJAM.
- `agc_prog`, `lower_agc`: our program (a CCS loop with INDEX, a subroutine with MP and DV, an
  overflow skip, an editing register, a channel), evaluated and lowered to C.
- `agc_host`: the tiles, each instruction covered and run as host code from random states, and our
  program of five instructions covered, assembled and run.

## Sources

The keys are in docs/refs.md, "Apollo Guidance Computer": [M9], [M9PS], [E2052], [AGCIS32], [R393],
[VAGC-ALM], [VAGC].
