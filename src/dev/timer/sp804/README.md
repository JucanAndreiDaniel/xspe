<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/timer/sp804` — ARM Dual-Timer Module (SP804)

Reusable ARM Dual-Timer Module SP804 description implementing the ARM Dual-Timer Module (SP804) Technical Reference Manual, ARM DDI 0271D (`[SP804]`).

## Features

- Dual independent 16-bit / 32-bit countdown timers (`0x000` and `0x020` stride `0x20`): `Load`, `Value`, `Control`, `IntClr`, `RIS`, `MIS`, and `BGLoad`.
- Free-running, periodic, and one-shot modes with clock prescaler (`/1`, `/16`, `/256`; undefined encoding `11` refused once via `dev-refuse`).
- Individual per-timer IRQ outputs (`sp804-irq`) and combined interrupt output (`sp804-combined-irq` / `dev-irq`).
- PrimeCell peripheral and component ID registers (`0xFE0..0xFFC`).
