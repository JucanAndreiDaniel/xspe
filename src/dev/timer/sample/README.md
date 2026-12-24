<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/timer/sample` — Sample Timer Device

Instructional template showing how to model a reusable timer, counter, or RTC under `src/dev/timer/`.

## Modeling rules

- **Layout & package:** Declare `:dev.timer.sample` in `package.lisp` and list files in `files.cmake` ([src/dev/README.md](../../README.md)).
- **Registers:** declared once, `defdevice` and a `defdevreg` line each ([src/core/devreg.lisp](../../../core/devreg.lisp)), and `define-device-access` makes the storage, reset, read and write. Shown here: named control bits, `devfield` / `set-devfield`, a `:w1c` status bit, a count that moves with time alone (`:moves`).
- **Deterministic virtual time:** Derive from `:dev` ([src/dev/dev/dev.lisp](../../dev/dev.lisp)) and advance counters solely from virtual guest cycles/ticks (`sample-timer-tick`), never reading host clocks or calling OS sleep functions.
- **No `machine.cmake` or host specifics:** Scheduling and pacing belong in `src/lib/sched.lisp` and `src/run/`.
