<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/irq/mpic` — OpenPIC / PowerPC MPIC

Reusable OpenPIC / PowerPC Multiprocessor Interrupt Controller description implementing the OpenPIC Register Interface Specification 1.2 (`[OPENPIC]`) and Freescale MPIC (`[MPIC]`).

## Features

- Global configuration (`FRR`, `GCR` with self-clearing reset, `VIR`, `PIR`, `SVR`, `TFRR`).
- 64 interrupt sources (`IVPR`/`IDR`) with mask, polarity, edge/level sense, 4-bit priority, vector, and CPU destination mask.
- 4 global countdown timers (`GTCCR`, `GTBCR`, `GTVPR`, `GTDR`) stepped deterministically via `mpic-tick`.
- 4 inter-processor interrupt channels (`IPIVPR`, per-CPU `IPIDR`).
- 4 CPU interfaces with `CTPR`, `WHOAMI`, `IACK` (atomic acknowledge with nesting priority stack), and `EOI`.
