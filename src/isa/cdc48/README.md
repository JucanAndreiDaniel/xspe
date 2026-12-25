# src/isa/cdc48 — CDC's 48-bit line: the 1604 (the 3600 and the 24-bit 3000s to come)

One description of the 1604's central processor ([C1604RM]), instantiated
for each model (`model/<name>.lisp`, `XSPE_CDC48_MODELS`) as an ISA of its
own on the one state `CDC48`. It works as a guest (decoder, executor,
step, run, assembler) and as a host (encoders, the emitter, isel tiles in
src/isel/c48.lisp, prices from the manual's average times).

## Models

| Model     | Machine        | Notes |
|-----------|----------------|-------|
| `cdc1604` | CDC 1604, 1604-A, 1604-C | 32768 48-bit words |
| `cdc3600` | CDC 3600 | 262144 48-bit words (8 x 32K banks, OB/IB, storage protect) |
| `cdc3300` | CDC 3300 (3000 lower series) | 262144 24-bit words, one instruction/word, distinct opcode table, 16x2K Page Index File |

The 3600 (its 48-bit successor) and the 3200/3300 (24-bit) are models to
come: [C3600RM] has no text layer, [C3300RM] and [C3200RM] are not read
yet. The 3000 lower series shares the 1604's word and addressing; a
24-bit model takes `:width 24` words and a 15-bit or 17-bit m.

## The state and the instruction word

- A and Q (48 bits, the `gpr` file, places 0 and 1), B1-B6 (15 bits,
  `breg`; B0 reads 0), P as a half-step address (the word in bits 15-1,
  bit 0 the half: 0 upper, 1 lower), the fault indicators, the jump and
  stop keys.
- An instruction is 24 bits: f (6), b (3), m (15). b = 7 is an indirect
  word whose low 18 bits are the new b and m; b 1-6 adds Bb to m by the
  one's complement adder (state.lisp, `with-m`, `with-indirect`).
- Storage is the flat memory: a 48-bit word as 64 bits big-endian at 8
  times its address.
- Exits: a half exit goes to the lower instruction of P's step, a full
  exit to the upper instruction of the next step (the manual's "skip");
  a jump goes to the upper instruction of a step; a return jump stores
  P + 1 in the upper address of m and goes on at m + 1.
- System mode (`mmu.lisp`, `sys.lisp`, `cdc48-sys-mode = 1`, `cdc48-reset-sys`,
  `<model>-step-sys`, `<model>-run-sys`): adds CDC 3600/3800 Monitor vs
  Program mode, Program-mode relocation (`reloc-base`, `reloc-limit`),
  storage-protect bounds enforcement (`bounds-lo`, `bounds-hi`), 3300
  16x2K Page Index File helpers, 32-bit interrupt mask & Bank-0 vector
  dispatch (`cdc48-deliver-irq`, `cdc48-return-monitor`), executive `EXF`
  system controls, and 8 bidirectional DMA I/O channels. When
  `cdc48-sys-mode` is 0 (default), standalone user-mode and `io.lisp`
  behaviour is unchanged.

## Arithmetic

One's complement with the subtractive adder: -0 + -0 is -0, -0 - +0 is -0,
x - x is +0. Overflow, divide, shift (a count past 127) and exponent set
fault indicators; EXF 0 00070 clears them, EXF 7 001x0/001x1 senses them.

## Refused, and not verified

- FAD, FSB, FMU, FDV: the manual's steps (2-21 to 2-24, appendix I's
  format). The rounding (1 added to the magnitude when the first bit
  below the coefficient is 1), Q's residue, zero results, FMU with a zero
  A and FDV by zero are *unverified* (sem.lisp says which source each
  rule follows). `+refused-float+` is kept for no instruction.
- External equipment: io.lisp has none (`+refused-io+` on INT, OUT and
  buffer starts); a machine sets `XSPE_CDC48_IO OFF` and defines it.
- *Unverified*: the MUF and DVF scaling, -0 for AJP/QJP's plus and minus,
  the registers after a divide fault, ENI/INI's adder.

## Tests

tests/isa/cdc48: `cdc48_sem` (hand-worked cases), `cdc48_enc` (every
encoder against `isa-encode`, round trips, the emitter, prices),
`cdc48_prog` and `lower_cdc48` (a program run evaluated and in C), and
`isel_c48` (the 1604 on itself: 16 of 16 results covered, verified).

No emulator cross-check yet: the semantics follow [C1604RM] only.
