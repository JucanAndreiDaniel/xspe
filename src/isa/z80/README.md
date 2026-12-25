<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/z80: the Zilog Z80

Package `ISA.Z80`. The Zilog Z80 8-bit CPU ([Z80UM], docs/refs.md), in its
guest role: main and alternate register sets, `IX` and `IY`, `I` and `R`,
internal `WZ` (`MEMPTR`) register and `Q` flag latch, unprefixed, `CB`,
`DD`/`FD`, `DD CB`/`FD CB` and `ED` instruction groups, exact undocumented
flags (`BIT n,(HL)`/`(IX+d)`/`(IY+d)` bits 5/3 from `WZ`, `SCF`/`CCF`
`Q`-latched bits 5/3, block transfer/search/I/O flags including repeating
iterations), NMI and interrupt modes 0, 1 and 2, with T-state cycle counting.

## Files

| File | Contents |
|---|---|
| `package.lisp` | the `ISA.Z80` package |
| `state.lisp` | `z80` struct (`WZ`, `Q`, main/alt regs, flags, control flow), `defmem` |
| `bus.lisp` | notinline `z80-bus-read8`, `z80-bus-write8`, `z80-io-read8`, `z80-io-write8` |
| `sem.lisp` | register pair/indexed helpers, flags, 8/16-bit ALU, DAA, rotates/shifts, block ops |
| `sys.lisp` | overridable `z80-reti-hook` & `z80-irq-ack-hook`, 8-channel IEI/IEO daisy-chain interrupt controller, NMI/IRQ helpers, 64 KiB I/O port helpers, `z80-reset-sys` |
| `exec.lisp` | opcode decode (`CB`, `ED`, `DD`/`FD`, main), interrupts (`NMI` `#x0066`, `IM 0/1/2`, `RETI`/`RETN`), `z80-step`, `z80-run`, `z80-reset` |

## Gaps

- Guest interpreter only (no host role or recompiler yet).
- Per-instruction T-state counting rather than per-M-cycle bus timing.
