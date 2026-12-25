<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/tricore: Infineon TriCore (TC1.3 through TC1.6.2)

One description for the Infineon TriCore 32-bit microcontroller/DSP architecture (package `ISA.TRICORE`), instantiated for each CPU model in `XSPE_TRICORE_MODELS` (`tc13`, `tc131`, `tc16`, `tc161`, `tc162`).

## Layout

| File | Contents |
| --- | --- |
| `package.lisp` | Package `ISA.TRICORE` exports |
| `model.lisp`, `model/*.lisp` | CPU models (`tc13`, `tc131`, `tc16`, `tc161`, `tc162`), each defining 16-bit and 32-bit little-endian ISAs (`<model>-16`, `<model>-32`) |
| `state.lisp` | `tricore` state struct (16×32-bit D regs / 64-bit E pairs, 16×32-bit A regs, PSW, PCXI/FCX/LCX CSA links, SYSCON/BTV/BIV/ICR/ISP/CPU_ID/CORE_ID, DPR0..15/CPR0..7 & DPRE/DPWE/CPXE MPU regs, CSFR array, PC/NPC), split-immediate helpers |
| `deftc.lisp` | `deftricoreenc`, `deftricorecsfr`, and `deftricore` per-model instruction definer |
| `gen/opcodes.lisp`, `gen/csfr.lisp` | Generated 16/32-bit encodings (827 instructions) and 114 CSFRs from QEMU `target/tricore/tricore-opcodes.h` and `csfr.h.inc` (`tools/isagen/tricore.lisp`, target `tricore-regen`) |
| `mmu.lisp` | TC1.6 MPU range protection checks (`DPR0..15`/`CPR0..7`, `DPRE`/`DPWE`/`CPXE`, `SYSCON.PROTEN`, MPR/MPW/MPX traps) |
| `sys.lisp` | CSFR read/write dispatch, CSA upper/lower context save/restore chain (`SVLCX`/`RSLCX`/`BISR`/`RET`/`RFE`/`LDLCX`/`STLCX`/`LDUCX`/`STUCX`), privileged/system instructions (`MFCR`/`MTCR`/`ENABLE`/`DISABLE`/`ISYNC`/`DSYNC`/`DEBUG`/`SYSCALL`/`TRAPV`/`TRAPSV`/`RFM`) |
| `alu.lisp` | 16- and 32-bit integer arithmetic (carrying, saturating, advance overflow), address ALU, logical/shift, bitfield extract/insert, bit ops, conditional select/add, multiply/MADD/MSUB/divide, IEEE 754 single-precision FPU |
| `mem.lisp` | 16- and 32-bit loads, stores (short/long offsets, pre/post-increment, 18-bit absolute), LEA, SWAP.W and CMPSWAP.W (MPU-checked when `SYSCON.PROTEN=1`) |
| `branch.lisp` | 16- and 32-bit jumps, hardware LOOP, CALL with CSA upper-context save, FCALL/FRET, JL/JI |
| `exc.lisp` | BTV trap dispatch (Classes 0..7, TIN in `D[15]`, `ISP` switch) and BIV interrupt dispatch (`ICR.IE`/`CCPN`/`PIPN`, 8/32-byte vector spacing), `tc-reset` |
| `exec.lisp` | Per-model decoders (`<model>-decode16/32`), executors, `<model>-step`, `<model>-run`, `<model>-start`, `<model>-sys-start` |
| `asm.lisp`, `enc.lisp` | Compile-time test assembler (`tc-encode`, `tc-assemble`) and run-time encoders (`tc-enc/<name>`) |

## Regenerating `gen/`

Configure with `-DXSPE_REGEN=ON` and run `ninja tricore-regen` (tested by `tricore_opcodes_regen` and `tricore_csfr_regen`). The generator (`tools/isagen/tricore.lisp`) reads QEMU's `target/tricore/tricore-opcodes.h` and `target/tricore/csfr.h.inc` ([QEMU-TRICORE]).
