<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/linux: Linux's system calls

Guest ISAs and packages: `OS.LINUX.X86-64`, `.I386`, `.ARM` (EABI), `.A64`, `.RV64`, `.PPC64`, `.O32` (MIPS). Each
has its own table (`svc-decl`, `svc-decl-by-name`) and its own constants.

A machine composes it with `set(XSPE_MACHINE_OS linux)` and writes
`(define-unix-dispatch name linux-<isa>)` over its guest's registers, which the convention names
(`unix-conv-fact`). It gives the files with `unix-path-open`. A kit that runs on Linux takes its header from
`tools/osgen/osnums.lisp` (`--set unix_system=linux-x86-64`).

| File | What |
|---|---|
| `gen/*.lisp` | numbers and constants, by `tools/osgen/osgen.py` [OSGEN-LINUX]: do not edit |
| `linux.lisp` | the conventions [MANSYSCALL] and the systems, with their declared differences |
| `struct.lisp` | `struct stat` and `timespec` (64-bit, little-endian) |

Android's own HLE (`src/os/android`) has a Linux AArch64 dispatch of its own. It does not use these tables yet.

## Licence

Linux is GPL-2.0-only. xspe takes facts of its binary interface only (numbers, names, values, layouts) and writes
them in its own form. Do not copy text, code or comments of the kernel into this folder.
