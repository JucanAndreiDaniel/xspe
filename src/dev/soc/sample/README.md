<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/soc/sample` — Sample SoC Collection

Instructional template showing how to compose multi-block SoC peripherals under `src/dev/soc/`.

## Modeling rules

- **Layout & package:** Declare `:dev.soc.sample` in `package.lisp` and list files in `files.cmake` ([src/dev/README.md](../../README.md)).
- **Registers:** declared once, `defdevice` and a `defdevreg` line each ([src/core/devreg.lisp](../../../core/devreg.lisp)), and `define-device-access` makes the storage, reset, read and write. Shown here: rows of registers (`:count`) that go through the sub-blocks' own read and write, and their lines ORed.
- **Compositional reuse:** Compose shared `:dev` / `dev.<cat>.<chip>` sub-blocks inside one SoC struct and route MMIO windows + aggregated IRQ lines declaratively.
- **No `machine.cmake` or host specifics:** Top-level machine wiring (`XSPE_GUESTS`, `XSPE_MACHINE_OS`, memory maps) belongs in `src/sys/<machine>/`.
