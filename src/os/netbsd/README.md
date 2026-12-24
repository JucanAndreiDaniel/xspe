<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/netbsd: NetBSD's system calls

Packages `OS.NETBSD.X86-64` and `OS.NETBSD.A64`, one numbering, over [`../unix`](../unix/README.md). A call that
fails sets the carry flag and gives the positive errno (`unix-result-word`, `unix-result-flag`).

| File | What |
|---|---|
| `gen/tables.lisp` | numbers, argument counts and constants of NetBSD 10.2, by `tools/osgen/osgen.py` [OSGEN-NETBSD]: do not edit |
| `netbsd.lisp` | the conventions [NETBSDTRAP], the systems and the differences |
| `struct.lisp` | `struct stat` and `timespec` |

## Differences

- On a64 the call's number is the immediate of `SVC` (`:number :immediate`). A machine gives that immediate to the
  dispatch.
- A call whose ABI changed has a versioned name (`__fstat50`) and a new number. The old number is refused.
- `lseek`, `ftruncate` and `mmap` have a padding word before the 64-bit offset (`:pads`).

## Gaps

- The indirect calls (`syscall`, `__syscall`) are refused.
- A second result register (`rdx`, `x1`) is not given.

NetBSD's sources are BSD-licensed: you can port them, and you must keep their copyright lines.
