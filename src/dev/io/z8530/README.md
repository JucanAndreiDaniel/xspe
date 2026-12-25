<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/io/z8530` — Zilog Z8530 / Z85C30 SCC Dual Serial Communications Controller

Reusable dual-channel Zilog Z8530 / Z85C30 Serial Communications Controller (SCC) with Channel A & B Control/Data ports, Write Registers `WR0..WR15`, Read Registers `RR0..RR15`, per-channel RX/TX FIFOs, baud rate time constant (`WR12`/`WR13`), interrupt priority/IUS state, and `IACK` vector generation.

## Specification

- Zilog Z8530 / Z85C30 SCC / ESCC User's Manual (`[Z8530]`, UM0109): Channel A & B register pointer scheme (`WR0`), hardware/channel reset (`WR9`), interrupt vector modification (`WR2`/`RR2`/`WR9.VIS`), interrupt pending (`RR3`), and receive/transmit status (`RR0`/`RR1`).

## Wiring

Instantiate with `make-z8530`, reset with `z8530-reset`, map ports `0..3` (`ctrl-b`, `data-b`, `ctrl-a`, `data-a`) to `z8530-read` / `z8530-write` (or call `z8530-ctrl-read`/`write` and `z8530-data-read`/`write` directly for custom board address wiring), push incoming bytes with `z8530-receive`, and drain transmitted bytes with `z8530-take-tx`.
