<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/io/sample` — Sample I/O Device

Instructional template showing how to model a reusable GPIO, serial, or parallel I/O peripheral under `src/dev/io/`.

## Modeling rules

- **Layout & package:** Declare `:dev.io.sample` in `package.lisp` and list files in `files.cmake` ([src/dev/README.md](../../README.md)).
- **Registers:** declared once, `defdevice` and a `defdevreg` line each ([src/core/devreg.lisp](../../../core/devreg.lisp)), and `define-device-access` makes the storage, reset, read and write. Shown here: a `:ro` register computed at each read, a 32-bit `:w1c` register.
- **Lines:** Derive from `:dev` ([src/dev/dev/dev.lisp](../../dev/dev.lisp)) and expose line state through `dev-irq`.
- **No host I/O calls:** Keep host console/PTY/serial wiring in `src/sys/` or `tools/ctil/resolute/`, never inside `src/dev/`.
