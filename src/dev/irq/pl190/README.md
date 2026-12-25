<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/irq/pl190` — ARM PrimeCell PL190 Vectored Interrupt Controller

Reusable ARM PrimeCell PL190 VIC description implementing the ARM PrimeCell Vectored Interrupt Controller (PL190) Technical Reference Manual, ARM DDI 0181 (`[PL190]`).

## Features

- 32 interrupt lines with hardware raw status, software interrupt set/clear (`VICSOFTINT`/`VICSOFTINTCLEAR`), IRQ/FIQ routing (`VICINTSELECT`), and enable set/clear (`VICINTENABLE`/`VICINTENCLEAR`).
- 16 prioritized vectored IRQ slots (`VICVECTADDR0..15`, `VICVECTCNTL0..15`) plus default non-vectored address (`VICDEFVECTADDR`).
- Hardware priority masking on `VICVECTADDR` read and end-of-interrupt release on `VICVECTADDR` write.
- Protection register (`VICPROTECTION`) and PrimeCell peripheral/component ID registers (`0xFE0..0xFFC`).
