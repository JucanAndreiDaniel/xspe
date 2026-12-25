<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/timer/goldfish` — Android / QEMU Goldfish RTC

Reusable Goldfish Real Time Clock description implementing the Goldfish virtual hardware RTC specification and Linux `rtc-goldfish` interface (`[GOLDFISH-RTC]`).

## Features

- 64-bit nanosecond virtual clock with atomic high-word latching (`TIME_LOW` read latches `TIME_HIGH`).
- 64-bit alarm comparator (`ALARM_HIGH` + `ALARM_LOW` arms the alarm) with `ALARM_STATUS` and `CLEAR_ALARM`.
- Interrupt enable (`IRQ_ENABLED`) and interrupt clear (`CLEAR_INTERRUPT`), driving `dev-irq`.
- Deterministic virtual nanosecond progression via `goldfish-rtc-set-epoch`, `goldfish-rtc-tick`, and `goldfish-rtc-advance`.
