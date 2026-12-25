# UNIVAC 1100 (`ISA.U1100`)

The UNIVAC 1100 series: 36-bit words, one's complement, a subtractive adder. Two models, each its own ISA
on one state: the 1107 ([U1107]) and the 1108 ([U1108-R1]). [U1108-R1] calls the 1108 the "program
compatible successor" of the 1107.

| File | What |
|------|------|
| `model.lisp`, `model/` | the models: `u1108` (18-bit addresses, `:u1108`), `u1107` (16-bit addresses, `:u1107`) |
| `state.lisp` | the 128 control registers, P, the PSR/Designator Register, SLR, Base Registers B0..B31, BDT L0..L7, ASA/ICS, I/O channels, main storage, the exceptions |
| `mmu.lisp` | Basic Mode Storage Limits Register (SLR) & BI/BD/BS relocation, Extended Mode Base Registers B0..B31 & Bank Descriptor Table (BDT) addressing |
| `ops.lisp` | the one's complement adder, the address (index, increment, indirect chain), the j field, the products, the divides, the shifts |
| `sys.lisp` | PSR/Designator sync, guard mode privilege, privileged instructions (`LPS`, `LSL`, `PAIJ`, `AAIJ`, `SCN`, `III`, `SIL`, `LCR`, `TS`, `075` I/O), ASA & ICS interrupt/fault delivery, real-time clock |
| `sem.lisp` | the table of codes, each with its body and the models that have it |
| `exec.lisp` | per model: the executor, the decoder, the step (`M-step`, `M-step-sys`), the run (`M-run`, `M-run-sys`) |
| `enc.lisp` | the host role: per model the run-time encoders, the times, the refused tiles |

## The table: written by hand

The table comes from [U1108-R1] Appendix E and [U1107] Appendix A. The OCR of both tables is too poor
for a generator: it reads "3:2" for 32 and "01" for DI. There is no other source of the table in a form
that a program can read. `tests/isa/u1100/sem.lisp` checks the bodies against the manuals' worked
examples (74 checks).

## System mode (`mmu.lisp`, `sys.lisp`)

`u1100-reset-sys` activates full system mode (`sys-mode = 1`, keeping legacy `sys-mode = 0` user-mode runs unchanged):

- **Basic Mode (UNIVAC 1108)**: 36-bit Storage Limits Register (`LSL`, `u1100-load-slr`) bounds-checks I-bank and D-bank accesses and relocates via `BI`/`BD`/`BS` when `D7 = 0`; violations raise `:limit` (`MSR+0240`).
- **Extended Mode (Unisys 2200)**: 32 Base Registers `B0..B31` loaded from 8-level Bank Descriptor Tables `L0..L7` (`u1100-load-breg-bdt`), checking Void, `[lower..upper]` limits, executive bank privilege (`B16..B31`), and GAP/SAP read/write/execute permissions against Designator Register Processor Privilege `PP` (`DB14..DB15`) *(unverified)*.
- **Privileged instructions & Guard Mode**: When `D3 = 1` (Basic Mode) or `PP > 0` (Extended Mode), `LPS`, `LSL`, `PAIJ`, `SCN`, `III`, `SIL`, `LCR`, and `075` I/O channel instructions trap with `:guard` (`MSR+0241`); in Executive mode they execute their architectural state updates. `TS` atomically tests/sets bit 30 and traps with `:ts` (`MSR+0244`).
- **Interrupt & Fault Delivery**: `M-step-sys` delivers `ER` (`MSR+0242`), `:limit` (`MSR+0240`), `:guard`/`:illegal` (`MSR+0241`), `:ts` (`MSR+0244`), `:divide` (`MSR+0247`), `:irq` (`MSR+0250`), and `:bdt` (`MSR+0251`) through the Activity Save Area (Basic Mode) or an 8-word Interrupt Control Stack frame (Extended Mode), entering Executive mode (`D3=0`, `D4=1`, `D6=1`, `D7=1`, `PP=0`). `u1100-user-return` restores the saved context.

## Refused (legacy mode & undescribed parts)

Each refused part stops with its exception, P at the instruction.

| Name | What | Why |
|------|------|-----|
| `:float` | 076, the floating point | [U1107] and [U1108-R1] print different residues for one pair of inputs (FLSB and FAN). The examples are not checked. |
| `:io` | 075, the channels | No channel or device is described. |
| `:guard` | PAIJ, SCN, LPS, LSL, III, ALRM, EDC, DDC, SIL, LCR, LLA, TS | No guard mode, SLR or second CPU is described. |
| `:refused` | the searches (062 to 067, 071-00 to 07), BT (022) | The sources read do not give R1 and Xm after a find or a transfer. |
| `:refused` | the 1107's WAIT (072-00), LMLR (072-11), SFSH (073-06), IXJP (070), 042, 043 | Their full rules are not in the pages read. SFSH has the same code as the 1108's LSC, with another meaning. |
| bank relocation | the 1108's BI, BD, BS bases and the SLR | Addresses are absolute, as with D7 = 1. |

## Choices

- The PSR slot holds D0 to D8 at bits 0 to 8 and QW at bit 17: our layout. [U1108-R1] Fig. 9-1 has D8
  to D0 at bits 35 to 27. LPS and the interrupts, which read the PSR as a word, are refused.
- Main storage word w is the 8 bytes at 8w of core's memory.
- The minor codes (071 to 077) read the whole word: j is a part of their code.
- DSF puts its quotient in A+1 *(unverified)*. DF's remainder is the dividend modulo 2|U| *(unverified:
  the worked example has an even DI quotient)*.
- JK, HKJ: no jump key is set (no console is described). HJ stops with P at U *(unverified)*.
- AAIJ is a jump: no interrupt is described.

## As a host

- `enc.lisp` gives the run-time encoders (`U1108-ENC/LA` and so on) from the same encodings. They refuse
  a field that is too wide. `tests/isa/u1100/prog.lisp` writes our program with them: the code is the
  same as the assembled words, and each model gives the same F(30).
- The times of [U1108-R1] Appendix E and [U1107] Appendix A are in `enc.lisp` (`u1100-insn-time`).
- Refused: the tiles, with the reason `:operand-path`. Each operand goes through the index increment, the
  indirect chain and the j field, and its register address through the PSR's D6. Symexec sees one call,
  not a value.

## The 2200

The Unisys 2200 series is a skeleton: `model/u2200.lisp`. The maintainer will get a reference for it
later. The model is not in `XSPE_U1100_MODELS` by default, and a build that names it stops with the
reason. Its comment lists what the description needs: Basic Mode, Extended Mode as a mode of the model,
the models of the series, and the parts to refuse until described. A secondary source ([WP-2200]) says
that Basic Mode keeps the instructions of the 1108 *(unverified)*.
