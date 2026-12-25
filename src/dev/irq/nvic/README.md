<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/irq/nvic` — ARMv7-M / ARMv8-M NVIC, SCB, and SysTick

Reusable ARMv7-M / ARMv8-M System Control Space peripheral implementing the ARMv7-M Architecture Reference Manual (`[ARMV7M]`, Sections B3.2–B3.4).

## Features

- **NVIC** (`0x100..0x4EC`, `0xF00`): 240 external interrupts (`ISER`, `ICER`, `ISPR`, `ICPR`, `IABR`, byte-accessible `IPR0..59`, software trigger `STIR`).
- **SCB** (`0xD00..0xD24`): `CPUID`, `ICSR` (`VECTACTIVE`, `RETTOBASE`, `VECTPENDING`, `ISRPENDING`, NMI/PendSV/SysTick set & clear), `VTOR`, `AIRCR` (`VECTKEY` checked, `PRIGROUP`, `SYSRESETREQ`), `SCR`, `CCR`, `SHPR1..3`, `SHCSR`.
- **SysTick** (`0x010..0x01C`): 24-bit reloadable countdown timer (`SYST_CSR` with read-clears `COUNTFLAG`, `SYST_RVR`, `SYST_CVR`, `SYST_CALIB`) stepped via `nvic-systick-tick`.
- Full group-priority preemption arbitration (`nvic-pending-exc`, `nvic-ack-exc`, `nvic-ret-exc`) respecting `PRIGROUP`, `PRIMASK`, `FAULTMASK`, and `BASEPRI`.
