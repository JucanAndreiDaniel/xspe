<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/os/ps2`: the PS2's kernels

The PS2 has two kernels: the EE's, whose calls are `SYSCALL`s, and the IOP's, whose calls are the exports of its
libraries. The EE also calls servers on the IOP by RPC over the SIF. xspe answers all of these for a guest, on the
PS2's hardware ([src/sys/ps2](../../sys/ps2/README.md)); the guest ISAs are the R5900 and R3000A of `src/isa/mips`. A
call is declared here once, so that a kit which runs on a PS2 can take the same declarations. No kit does that yet.

- `svc.lisp` (package `OS.PS2`): the EE kernel's syscalls, numbers and names as ps2sdk's `syscallnr.h` [PS2SDK].
- `iopsvc.lisp` (package `OS.PS2.IOP`): the exports of the IOP's libraries, indices and names as ps2sdk's
  `exports.tab` files.
- `rpcsvc.lisp` (package `OS.PS2.RPC`): the functions of FILEIO, LOADFILE and the IOP heap.
- `files.cmake`: the declarations alone.
- `ee/`: the EE kernel as HLE (`kern.lisp`, `sys.lisp`) and the boot (`boot.lisp`).
- `iop/`: the IOP kernel and the RPC servers as HLE (`trap.lisp`, `iop.lisp`, `mcfs.lisp`, `iopk*.lisp`,
  `iopthr.lisp`, `iopsif.lisp`).

The bodies of `ee/` and `iop/` are in the machine's package `SYS.PS2` and share its globals, so the machine lists
them in its load order ([src/sys/ps2/files.cmake](../../sys/ps2/files.cmake)). They are not parametrised over the
machine state. [src/sys/ps2/README.md](../../sys/ps2/README.md) says what each does.

A body takes its numbers and prototype from the declaration: `(defps2-sc ("CreateThread") body...)`,
`(defiop "sysclib" ("memcpy") body...)`, and `iop-case` and `rpc-case` for a dispatcher with its own `case`.

A call that nothing answers is counted and, where it is declared, named: `kern: unknown syscall 131 FindAddress`,
`kern: TODO syscall 6 _LoadExecPS2`, `iop: thbase's function 21 CheckThreadStack has no HLE`.

Not declared yet: the functions of CDVDFSV, MCSERV and PADMAN, the structures that an RPC function takes, and the
SIF's system commands.
