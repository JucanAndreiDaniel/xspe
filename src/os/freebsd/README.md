<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/freebsd: FreeBSD's system calls

Packages `OS.FREEBSD.X86-64` and `OS.FREEBSD.A64`, one numbering. A call that fails sets the carry flag and gives
the positive errno (`unix-result-word`, `unix-result-flag`).

| File | What |
|---|---|
| `gen/tables.lisp` | numbers, argument counts and constants, by `tools/osgen/osgen.py` [OSGEN-FREEBSD]: do not edit |
| `freebsd.lisp` | the conventions [FREEBSDTRAP] and the systems |
| `struct.lisp` | `struct stat` and `timespec` |

The build compares each declared call's argument count with the count in `syscalls.master`.

FreeBSD's sources are BSD-licensed: you can port them, and you must keep their copyright lines.

Orbis OS (`src/os/orbis`, PS4 and PS5) descends from FreeBSD. It answers `libkernel`'s functions by NID and still
has its errno and open-flag values in its own code. To take them from here is open work.
