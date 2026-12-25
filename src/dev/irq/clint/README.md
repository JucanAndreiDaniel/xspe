<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/irq/clint` — RISC-V Core-Local Interruptor (CLINT / ACLINT)

Reusable RISC-V CLINT / ACLINT description implementing SiFive E31/U54 CLINT (`[SIFIVE-CLINT]`) and RISC-V ACLINT v1.0 (`[RVACLINT]`).

## Features

- Up to 16 harts with per-hart `msip` software interrupt pending registers (`0x0000 + 4*h`).
- Per-hart 64-bit `mtimecmp` timer compare registers (`0x4000 + 8*h`) and shared 64-bit `mtime` counter (`0xBFF8`).
- Supports both 32-bit (`clint-read` / `clint-write`) and 64-bit (`clint-read64` / `clint-write64`) bus accesses.
- Deterministic virtual time via `clint-tick` and `clint-advance`; outputs per-hart MSIP and MTIP status and mirrors them in `dev-irq`.
