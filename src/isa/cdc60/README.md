# src/isa/cdc60 — CDC's 60-bit central processor: the 6600, the 7600, the Cyber 170s

One description of the central processor (CP) of the 6000 series, kept by
the 7600 and the Cyber 70 and 170 series. Each machine is a model
(`model/<name>.lisp`, `XSPE_CDC60_MODELS`) and an ISA of its own on the one
state `CDC60`. The description works as a guest (decoder, executor, step,
run, assembler) and as a host (encoders, isel tiles from the same
semantics in src/isel/c60.lisp, and a cost model from the unit times).

## Models

| Model      | Machine                          | Features |
|------------|----------------------------------|----------|
| `cdc6600`  | CDC 6600 (6400, 6500)            | `:cejmej`; 00 stops the CP |
| `cdc7600`  | CDC 7600 (computational part)    | `:lcm :ecsword`; LCM copies and the exchange exit refused |
| `cyber173` | Cyber 171-174                    | `:cejmej :cmu` |
| `cyber175` | Cyber 175                        | `:cejmej :f175` |
| `cyber865` | Cyber 170-865/875 in 170 state   | `:cejmej :f175 :ecsword :clock :nowrap`; 21-bit RA and FL |

## The state and the instruction word

- X0-X7 (60 bits), A0-A7 and B0-B7 (18 bits, B0 zero), P as a parcel
  address (the word in bits 19-2, the parcel in bits 1-0), RA, FL, RAE,
  FLE, the exit mode, MA, the monitor flag ([C170HR] section 4).
- An instruction is 30 bits: the parcel at P and the next. A 15-bit one
  leaves the low 15 bits undecoded. A 30-bit one in the lowest parcel is
  an error exit. A jump goes to parcel 0 of its word.
- Central memory is the flat memory: a 60-bit word as 64 bits big-endian
  at 8 times its absolute address, the layout the PPs (src/isa/cdc12) read.
  A relative address is checked against FL and relocated by RA with the
  one's complement adder.
- Integer arithmetic is one's complement: the 18-bit increment adder and
  the 60-bit long adder (IX) are subtractive adders (A - B - borrow).
- Floating point (float.lisp): the 60-bit format of [C170HR] 5-9, the sum,
  product and quotient (plain, rounded, double), normalize, pack and
  unpack, the infinite and indefinite operands, the exit conditions.
- The exchange jump (`cdc60-exchange`): the 16-word package. The PP's EXN
  and MXN call it in a machine.
- System mode (`mmu.lisp`, `sys.lisp`, `cdc60-sys-mode = 1`, `cdc60-reset-sys`,
  `<model>-step-sys`, `<model>-run-sys`): adds checked CM `RA`/`FL`
  relocation helpers, built-in ECS/LCM `RAE`/`FLE` block and word
  transfers (`RL`, `WL`, `RXE`, `WXE`), static-subset 16×60-bit Exchange
  Package swap (`cdc60-exchange-sys`), `CEJ`/`MEJ` switch enforcement,
  PP-to-CP exchange request servicing (`EXN`/`MXN`/`MAN`), and automatic
  Monitor Exchange trap delivery on Job-mode exit conditions (including
  CDC 7600 `NEA`/`EEA`/`PSD`). When `cdc60-sys-mode` is 0 (default),
  standalone user-mode and `io.lisp` hooks remain unchanged.
- Not modelled: the instruction stack (code that changes itself within the
  stack runs the new words here), the 7600's I/O multiplexer, and the 800
  series' expanded addressing and enhanced block copy.

## Cross-check

The floating point golden files (tests/golden/cdc60_fcheck.out and
cdc60_fcheck175.out) were compared with DtCyber's float.c and shift.c
([DTCYBER], commit fe0ae6df) on the same operands: 3600 results each, all
equal, the 6600's limits and the 175's. The harness is outside the
repository (it links DtCyber's sources):

    cc -I$DTCYBER -o oracle main.c $DTCYBER/float.c $DTCYBER/shift.c
    awk '{print $1, $2, $3}' cdc60_fcheck.out | ./oracle 0 | diff - <(awk '{print $1, $4, $5}' cdc60_fcheck.out)

where main.c reads "op a b" lines (octal) and prints "op result shift"
from floatAdd, floatMultiply, floatDivide, shiftNormalize, shiftUnpack and
shiftPack (argument 1: the Has175Float feature).

One finding: [C170HR] 4-19 prints the positive ZX example as
`2026 4765 0000 0022 6420`. Its negative example, and DtCyber, put the
round bit at bit 5 after the six shifts, which gives `... 6240`. The test
takes 6240.

## Files

package, model (+ model/*), state, ops (the code table: encodings, models,
times), float, io (extended memory, none attached), sem, exec (decoder,
executor, step, run, the exchange jump), asm (a compile-time assembler),
enc, cost.

Tests: tests/isa/cdc60 (cdc60_sem, cdc60_enc, cdc60_fcheck,
cdc60_fcheck175, cdc60_prog, lower_cdc60) and tests/isel/c60.lisp
(isel_c60).
