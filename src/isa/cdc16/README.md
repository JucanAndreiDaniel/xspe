# src/isa/cdc16 — CDC's 16-bit line: the 1700 and the Cyber 18

One description of the 1700's processor ([C1700RM]), instantiated for
each model (`model/<name>.lisp`, `XSPE_CDC16_MODELS`) as an ISA of its own
on the one state `CDC16`. It works as a guest (decoder, executor, step,
run, interrupt, assembler) and as a host (encoders, the emitter, prices
from the manual's times, isel tiles in src/isel/c16.lisp).

## Models

| Model     | Machine              | Notes |
|-----------|----------------------|-------|
| `cdc1700` | CDC 1700 (1704, 1714) | the basic set, 32768 words |
| `cy18`    | Cyber 18 (the 1700 enhanced processor) | the basic set and the enhanced set ([CY18HR]), the 32K mode |

The Cyber 18 gives meaning to register reference codes with a delta
(ops.lisp, sem18.lisp): F1 0 the enhanced skips on R1-R4, 4 the enhanced
storage reference (two words, three with delta 0; index by any of R1-R4,
Q, A, I; register, memory and character forms), 5 the field reference,
6 decrement and repeat, 7 the transfer XFr, B the miscellaneous
instructions (LRG, SRG, ASC, GPE, GPO, page and bounds registers). Its
SLS, EIN, IIN, SPB, CPB and NOP are those codes with delta 0; a code
equal to EIN in its fixed bits is EIN, as the manual's cautions say.

## The state and the instruction word

- A and Q (16 bits, the `gpr` file, places 0 and 1), the mask M
  (`mreg`), P (15 bits), the OVERFLOW indicator, the interrupt system
  (active, and EIN's count of one more instruction), the program protect
  fault, the console's SELECTIVE STOP, SELECTIVE SKIP and PROGRAM PROTECT
  switches, a protect bit for each word.
- Index register 1 is Q; index register 2 (I) is the storage word 00FF.
- The instruction word of the description is the three words at P, P + 1
  and P + 2 (48 bits). A storage reference instruction is F (1-F), r, i,
  q, x and delta; with delta 0 the second word is its address or
  constant, and the next instruction is at P + 2 (table 3-2).
- Storage is the flat memory: a 16-bit word big-endian at 2 times its
  address.
- Interrupts: the machine calls `<model>-interrupt` with a line; P and
  the OVERFLOW indicator go to 0100 + 4 times the line, the run goes on
  at the word after it, the system is off until EXI.
- System mode (`mmu.lisp`, `sys.lisp`, `cdc16-sys-mode = 1`, `cdc16-reset-sys`,
  `<model>-step-sys`, `<model>-run-sys`): adds Cyber 18 page mapping
  (`APM`/`PM0`/`PM1` over the 64 9-bit page registers), `LUB`/`LLB`
  unprotected bounds checking, jump-from-unprotected-to-protected fault
  detection, the 16-level priority interrupt controller (`cdc16-raise-irq` /
  `cdc16-poll-irq`), 16-station A/Q I/O channel controller, Cyber 18 port
  and micro-control ops (`SIO`, `SPS`, `DMI`, `EMS`, `ECC`), and the
  halt/status register (`cdc16-status-word`). When `cdc16-sys-mode` is 0
  (default), standalone user-mode and `io.lisp` hooks remain unchanged.

## Arithmetic

One's complement with the subtractive adder: -0 + -0 is -0, -0 - +0 is
-0. MUI and DVI work on the magnitudes; the signs follow the manual's
cases (3-20). The OVERFLOW indicator stays set until SOV.

## Not verified

- An I/O address with no equipment: a Reject (io.lisp). A machine sets
  `XSPE_CDC16_IO OFF` and defines `cdc16-io-in` and `cdc16-io-out`.
- DVI's remainder sign when it is not 0, the registers after a DVI
  overflow, SNO and SNF leaving the indicators, an unassigned code (a
  pass), a jump from unprotected into protected storage (no fault).
- No parity errors: SPE never skips, SNP always does.
- The Cyber 18: only the 32K mode (the 65K mode's 16-bit indirect
  addresses and the page mapping are not described: APM, PM0, PM1, WPR,
  LUB and LLB only keep their values). LMM and CBP have no effect; SIO,
  SPS, DMI and EMS (ports, M05 devices, micro interrupts, micro
  sequences) are refused (`+refused-micro+`). LRG and SRG's table order
  and the overflow's bit, ECC's status (0), a reserved field (no effect),
  and the basic set's times (the 1700's) are *unverified*.

## Tests

tests/isa/cdc16: `cdc16_sem` (the manual's addressing examples and
hand-worked cases), `cdc16_enc` (every encoder against `isa-encode`,
round trips, the emitter, prices), `cdc16_prog` and `lower_cdc16` (a
program run evaluated and in C), and
`isel_c16` (the 1700 and the Cyber 18 on themselves: 10 of 10 results
covered, verified; the enhanced instructions name their register by Rb,
so none has one result for a tile yet).
STA and STQ are no tiles: the program protect check reads the switches
and the protect bits.

No emulator cross-check yet: the semantics follow [C1700RM] only.
