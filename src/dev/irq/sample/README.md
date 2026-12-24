<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/irq/sample` — Sample IRQ Controller

Instructional template showing how to model a reusable interrupt controller under `src/dev/irq/`.

## Modeling rules

- **Layout & package:** Declare `:dev.irq.sample` in `package.lisp` and list files in `files.cmake` ([src/dev/README.md](../../README.md)).
- **Registers:** declared once, `defdevice` and a `defdevreg` line each ([src/core/devreg.lisp](../../../core/devreg.lisp)), and `define-device-access` makes the storage, reset, read and write. Shown here: a `:ro` register, a read that acts (`:read-acts`), a `:wo` command register that acts where the write has its low byte (`mask`).
- **Deterministic line aggregation:** Derive from `:dev` ([src/dev/dev/dev.lisp](../../dev/dev.lisp)), keep pending and enable in registers and the lines in service in the struct, and drive `dev-irq` so machines in `src/sys/` wire it straight to the CPU exception/interrupt input.
- **No `machine.cmake` or host specifics:** Never reference host signals or platform threading APIs.
