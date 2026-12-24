<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/unix: what the Unix and POSIX systems share

Package `OS.UNIX`. A system's own folder (`src/os/linux`, `src/os/freebsd`, `src/os/dragonfly`) gives the data; this folder gives
the meaning, once. The same declarations answer a guest's calls and make the calls of a kit that runs on the system.

| File | What |
|---|---|
| `package.lisp`, `files.cmake` | the area |
| `model.lisp` | the declaration forms, all read at transpile time |
| `calls.lisp` | each shared call, its arguments and result, once ([POSIX]) |
| `serve.lisp` | the semantics served, as macros of a system, and `define-unix-dispatch` |

## Adding a system

1. Add the system to `tools/osgen/osgen.py` (`SYSTEMS`): a function that reads its pinned tables and gives
   numbers and constants. Pin each input in `cpmfile.json` (`osgen-<system>:<path>`) and cite it in `docs/refs.md`
   with its commit and licence. A system with no table that may be read has a hand-written declaration file with the
   same forms, one citation for each fact.
2. In `src/os/<system>/`: `README.md`, `files.cmake` (include `../unix/files.cmake`), `package.lisp` (a package for
   each numbering), the conventions (`define-unix-conv`), the systems (`define-unix-system`) and the layouts.
3. Declare each difference: `:calls` maps the system's own name to the shared call, `:refused` names a call and
   the reason, `:pads` names the argument words that mean nothing. Do not test the system or the ISA at run time,
   and do not write a special case in `serve.lisp`.
4. Add a shared call to `calls.lisp` only when its meaning is that of every system that has it.

## Refusals

A call is refused by its number and name with the system's ENOSYS when it is not declared, is declared but not
served, is in `:refused`, or takes arguments that are on the guest's stack. An open flag that nothing here does is
EINVAL.

## Gaps

- Served: `_exit`, `read` and `write` (not the console's input), `open`, `openat` (below the working folder only),
  `close`, `lseek`, `getpid`. The other declared calls are not served.
- One result register. A second one (FreeBSD's `rdx` of `fork` and `pipe`, o32's `v1`) is not given.
- A 64-bit argument on a 32-bit ABI (two registers) is not read.
- Layouts are declared for 64-bit little-endian ABIs only.
- Only the trap boundary. A system whose stable interface is a library (AIX) or messages (Mach, GNU Hurd) needs a
  binding of its own beside `define-unix-conv`.
