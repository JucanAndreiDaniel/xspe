# src/isa/cdc12 — CDC's 12-bit line: the 160, the 160-A, the 6000 and Cyber 170 PPs

One description of Control Data's 12-bit processors. The 160 (1960) became
the 160-A, and its order code, widened to an 18-bit A, became the
peripheral processor (PP) of the 6000 series and of the Cyber 170. Each is
a model (`model/<name>.lisp`, `XSPE_CDC12_MODELS`) and an ISA of its own on
the one state `CDC12`, as the 6502's models are. The description works as a
guest (decoder, executor, step, run, assembler) and as a host (encoders,
isel tiles from the same semantics: src/isel/c12.lisp, a cost model from
the manuals' times).

## Models

| Model     | Processor                         | A  | Properties and features |
|-----------|-----------------------------------|----|-------------------------|
| `cdc160`  | CDC 160 [CDC160PM]                | 12 | one bank; `:lsum` (LS: logical sum) |
| `cdc160a` | CDC 160-A [CDC160ARM]             | 12 | 8 banks; `:two-word :nop-undef :banks` |
| `pp6000`  | 6000 series PP [C6000HR]          | 18 | 12 channels; EXN |
| `pp170`   | Cyber 170 PP [C170HR]             | 18 | 24 channels; `:mxn :nohang` (MXN, MAN; bit 5 of d) |

## The state and the instruction word

- Memory: 12-bit words in 16-bit big-endian cells of the state's own space
  (`DEFMEM :space 16`, 64 K cells: the 160-A's 8 banks of 4096 words). The
  central memory a PP reads (CRD ...) is the flat memory, a 60-bit word as
  64 bits big-endian at 8 times its address (the cdc60 CP ISA's layout).
- An instruction is 24 bits: the word at P in bits 23-12, the word at P+1
  below. A one-word instruction's encoding leaves the low 12 bits free.
- Arithmetic is one's complement, by the subtractive adder: A - B is
  `A - B - borrow` wrapped; A + B is A - (complement B). -0 results only
  from -0 + -0 and -0 - +0 ([CDC160ARM] 2-1).
- P and the PP index adder add end-around at 7777: a sum of 7777 or more
  takes one more ([C170HR] table 4-9).
- A "hang" (a channel not ready, no word to read) leaves P at the
  instruction and sets `cdc12-wait`: the next step tries it again.
- Channels, the central memory, the exchange jump and the 160s' normal
  I/O are functions of io.lisp, with no equipment. A machine sets
  `XSPE_CDC12_IO` OFF and defines them.
- System mode (`sys.lisp`, `cdc12-sys-mode = 1`, `<model>-step-sys` /
  `<model>-run-sys` / `cdc12-reset-sys`): adds the 160-A buffer channel
  (`BLS`, `CBC`, `ATE`, `ATX`, `IBI`, `IBO`), 4-line interrupt controller
  (bank 0 vectors `0010`–`0040`, lockout cleared by `CIL`), the PP
  24-channel R/W/F/A/D interface (`ACN`, `DCN`, `FAN`, `FNC`, `IAN`,
  `IAM`, `OAN`, `OAM`, `AJM`, `IJM`, `FJM`, `EJM`), PP-to-CP Exchange
  Jump trigger (`EXN`, `MXN`, `MAN`, `RPN`), and deadstart (`cdc12-deadstart`).
  When `cdc12-sys-mode` is 0 (default), standalone user-mode and `io.lisp`
  hooks keep their original behaviour.
- Not modelled: the 160-G's extra codes.

## Files

package, model (+ model/*), state, ops (the code tables, each row its
encoding, models and time), io, sys (system-mode channels, 160-A buffer
and interrupts, PP exchange trigger), sem (the semantics), exec (decoder,
executor, step, step-sys, run, run-sys per model), asm (a compile-time
assembler), enc (the host role's encoders), cost.

Tests: tests/isa/cdc12 (cdc12_sem, cdc12_enc, cdc12_prog, lower_cdc12) and
tests/isel/c12.lisp (isel_c12).
