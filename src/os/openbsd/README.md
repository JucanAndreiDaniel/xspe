<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/openbsd: OpenBSD's system calls

Packages `OS.OPENBSD.X86-64` and `OS.OPENBSD.A64`, one numbering, over [`../unix`](../unix/README.md). A call that
fails sets the carry flag and gives the positive errno (`unix-result-word`, `unix-result-flag`).

| File | What |
|---|---|
| `gen/tables.lisp` | numbers, argument counts and constants of OpenBSD 8.0, by `tools/osgen/osgen.py` [OSGEN-OPENBSD]: do not edit |
| `openbsd.lisp` | the conventions [OPENBSDTRAP] and the systems |
| `struct.lisp` | `struct stat` and `timespec` |

## A kit calls libc

The kernel takes a system call only from the instruction that the process's table of pins gives for its number.
It kills the process otherwise [OPENBSDPIN]. In a dynamic program that table is libc's, so a kit calls libc. The
conventions say `:from :libc`, and the header of `tools/osgen/osnums.lisp` defines `XSPE_SYSCALL_FROM_LIBC` and
gives no trap function.

## Gaps

- A static kit could have a table of its own (`PT_OPENBSD_SYSCALLS`). Nothing here writes it.
- A guest's calls are answered from any address: the pins, and the `MAP_STACK` check of the stack pointer, are not
  checked.

OpenBSD's sources are BSD-licensed or ISC: you can port them, and you must keep their copyright lines.
