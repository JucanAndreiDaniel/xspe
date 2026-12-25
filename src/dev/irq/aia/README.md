<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/irq/aia` — RISC-V Advanced Interrupt Architecture (APLIC + IMSIC)

Reusable RISC-V AIA description implementing the Advanced Interrupt Architecture Specification 1.0 (`[RVAIA]`).

## Components

- **`imsic.lisp` (`imsic`)**: Incoming MSI Controller interrupt file — 4 KiB MMIO doorbell (`seteipnum_le`, `seteipnum_be`), indirect CSR registers (`eidelivery`, `eithreshold`, `eip0..7`, `eie0..7`), `topei` priority selection, and atomic claim.
- **`aplic.lisp` (`aplic`)**: Advanced Platform-Level Interrupt Controller domain — `domaincfg`, `sourcecfg[1..1023]` (inactive, detached, edge1/0, level1/0, delegate), `setip`/`in_clrip`/`setie`/`clrie` bitmaps and `*num` registers, `target[1..1023]`, `genmsi`, MSI delivery queue (or direct `aplic-deliver-imsic`), and direct-mode IDC blocks (`idelivery`, `iforce`, `ithreshold`, `topi`, `claimi`).
