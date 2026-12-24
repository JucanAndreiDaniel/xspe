<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/bus/sample` — Sample Bus Device

Instructional template showing how to model a reusable bus or bridge under `src/dev/bus/`.

## Modeling rules

- **Layout & package:** Declare `:dev.bus.sample` in `package.lisp` and list files in `files.cmake` ([src/dev/README.md](../../README.md)).
- **The map:** `defbusmap` ([src/core/busmap.lisp](../../../core/busmap.lisp)), a line a thing: `:value` for the bridge's own registers, `:write :ignored` for one that software cannot write, `:window` for a range that a register moves, `:default` for what no line has (latched and refused once, `dev-refuse`).
- **No `machine.cmake` or host specifics:** Board address maps belong in `src/sys/<machine>/`.
