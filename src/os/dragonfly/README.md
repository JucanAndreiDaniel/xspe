<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/dragonfly: DragonFly BSD's system calls

Package `OS.DRAGONFLY.X86-64`, the only ISA of DragonFly. A call that fails sets the carry flag and gives the
positive errno (`unix-result-word`, `unix-result-flag`).

| File | What |
|---|---|
| `gen/tables.lisp` | numbers, argument counts and constants, by `tools/osgen/osgen.py` [OSGEN-DRAGONFLY]: do not edit |
| `dfly.lisp` | the convention [DFLYTRAP], the system and its differences (`:calls`, `:pads`) |
| `struct.lisp` | `struct stat` and `timespec` |

The build compares each declared call's argument count, with the padding words, with the count in
`syscalls.master`.

DragonFly's sources are BSD-licensed: you can port them, and you must keep their copyright lines. Some files
have the four-clause form with the advertising clause (`trap.c`): read those for facts only.

A second result word (`rdx`, of `fork` and `pipe`) is not given.
