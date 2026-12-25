<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/timer/pl031` — ARM PrimeCell PL031 Real Time Clock

Reusable ARM PrimeCell PL031 RTC description implementing the ARM PrimeCell Real Time Clock (PL031) Technical Reference Manual, ARM DDI 0224B (`[PL031]`).

## Features

- 32-bit 1 Hz virtual seconds counter (`RTCDR`) with load register (`RTCLR`), alarm match register (`RTCMR`), and control enable (`RTCCR`).
- Alarm interrupt mask (`RTCIMSC`), raw/masked status (`RTCRIS`, `RTCMIS`), and interrupt clear (`RTCICR`), driving `dev-irq`.
- PrimeCell peripheral and component identification registers (`0xFE0..0xFFC`: `0x31, 0x10, 0x04, 0x00, 0x0D, 0xF0, 0x05, 0xB1`).
- Deterministic virtual time via `pl031-set-epoch`, `pl031-tick`, and `pl031-advance`.
