<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/dos: MS-DOS

Package `OS.DOS` (`:cl :core :lib`). The guest is a real-mode 8086 program: `.COM` or MZ `.EXE`. The layer follows
MS-DOS 4.00 as Microsoft released it [MSDOS]. It reads no DOS file and holds none.

| File | What |
|---|---|
| `files.cmake`, `decls.cmake` | the area; `decls.cmake` is the declarations alone |
| `package.lisp`, `codes.lisp` | the package and the error codes |
| `svc.lisp` | each `INT 21h` function, declared once: served, or refused with its reason |
| `state.lisp` | the caller's registers, the memory accesses, the board's hooks |
| `arena.lisp` | memory control blocks |
| `proc.lisp` | PSP, environment, `.COM` and `.EXE` loading, `EXEC`, termination, keep resident |
| `file.lisp`, `fcb.lisp` | handles and devices; FCBs |
| `path.lisp` | full paths, the current directory, `MKDIR`, `RMDIR`, `CHDIR` |
| `search.lisp` | find first and next, and the FCB's search |
| `console.lisp` | console input and output, the line editor, Ctrl-C |
| `int.lisp` | the dispatch and `DOS-BOOT` |
| `i386.lisp` | the binding to IA-32 in real-address mode (`XSPE_DOS_I386`) |

## Composing from a board

- Guest memory 0 to FFFFFh (core's `MEM`) is DOS's megabyte.
- Define `dos-hw-putc`, `dos-hw-getc`, `dos-hw-time` and `dos-hw-date`. For files, define `dos-fs-open`,
  `dos-fs-unlink`, `dos-fs-rename`, `dos-fs-mkdir`, `dos-fs-rmdir` and `dos-fs-entry` (a directory's entry by
  index, `state.lisp`). Read, write, seek, size and close go to lib's `HOST-FS-*` unless the board defines them.
- A name that a file hook gets is a full path: `C:\`, upper case, `\` between the components. The board says which
  host folder `C:` is, and matches names without regard to case.
- `(dos-i386-boot cpu first top)`, then `(dos-i386-load cpu path env tail-segment tail-offset)`, then
  `dos-i386-step` until it answers 1. 2 means that the program waits for a key.
- Another CPU: set the registers with `dos-set-reg`, call `(dos-int vector)` and do what it answers
  (`+dos-iret+`, `+dos-go+`, `+dos-over+`, `+dos-wait+`).

[`src/os/townsos`](../townsos/README.md) takes its `INT 21h` numbers and error codes from here.

## The kit side

A program that runs on DOS takes its numbers from the same table: [`tools/dos/dosgen.lisp`](../../../tools/dos/dosgen.lisp)
writes an assembler include with each served function's number, a macro that makes the call, and the error codes. The
test programs of `tests/os/dos` use it. No kit uses it yet: the loader `tools/dosload` has its own numbers.

## Served and refused

`svc.lisp` is the list. A refused function says its name and reason one time, and answers `AL=FFh` (below `30h`) or
CF with error 1. A number that is not in the table answers `AL=0`, as DOS does. `CALL 5` (CP/M), `INT 25h`, `26h` and
`29h` say their name and end the program. `INT 28h` and `2Fh` return.

Served in part:

- `AH=4Bh`: `AL=00h` (run) and `03h` (overlay) only.
- `AH=44h`: `AL=00h` only. The high bytes of the devices' words are from memory *(unverified)*.
- `AH=33h`: `AL=00h` and `01h`. The input calls check Ctrl-C in each case; output does not.
- `AH=40h` with a count of 0 and an FCB block write of 0 records (they set a file's size) are refused.
- `AH=13h` with a wildcard is refused. `AH=17h` and `43h` are refused.
- A search gives 8+3 names alone, in the order of their names, not the disk's. It leaves out a host name that is not
  8+3, and says so one time. The drive has no volume label. A search for a device's name is refused. A program can
  continue a search until it starts 64 newer ones.
- A full path resolves `.` and `..` by their text. DOS also asks that the directory before `..` is there.
- `AUX` and `PRN` open, but a read or a write is refused.

## Gaps

- No machine uses this layer. One drive (`C:`). A search gives a file's attributes and time; no call reads or sets
  them by name or handle.
- No `INT 24h`: a host error returns from the call. No `INT 10h`, `16h` or other BIOS call: those are the board's.
- No A20 line, HMA, XMS or EMS. No device drivers, `CONFIG.SYS`, `COMMAND.COM` or SHARE.
- Output does not expand tabs or keep the cursor's column. The line editor has Backspace and Enter only.
- Not checked against a running DOS.
