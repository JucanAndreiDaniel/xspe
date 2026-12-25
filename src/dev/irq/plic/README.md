<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/irq/plic` — RISC-V Platform-Level Interrupt Controller

Reusable RISC-V PLIC description implementing the Platform-Level Interrupt Controller Specification 1.0.0 (`[RVPLIC]`).

## Features

- Up to 1023 external interrupt sources (IDs 1..1023; source 0 hardwired non-existent) with 32-bit priorities.
- Gateway pending/claimed tracking with level-sensitive re-assertion on completion.
- Up to 16 target contexts (8 harts M/S mode), each with 1024-bit enable mask, priority threshold, and atomic claim/complete.
- Deterministic context output via `plic-ctx-irq`, `plic-ctx-irq-mask`, and `dev-irq`.
