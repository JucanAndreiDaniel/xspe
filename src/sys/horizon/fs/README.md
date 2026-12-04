<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/horizon/fs: the storage of Horizon's file system service

Package `SYS.HORIZON.FS`. What fsp-srv (src/sys/horizon/service/fsp.lisp)
serves, and later the SDK's `nn::fs` functions that the kit answers with
no IPC. The behaviour is ScarletNX's `src/nx/hle/filesystem/fs.c` and
`src/common/filesystem/tree.c` at the commit before its fsp-srv went
(3e55ae45, [SCARLETNX]); its RomFS builder is Eden's
`fsmitm_romfsbuild.cpp` ([EDEN]).

| File | What |
|---|---|
| `package.lisp` | `SYS.HORIZON.FS` |
| `host.lisp` | the platform's file system (the `host-fs-` interfaces, as the PS3's lv2 declares them), with a reference in memory for the tests |
| `path.lisp` | fs's results; a guest's path read from its buffer and normalized (separators, `.`, `..`, the refusals) into one of two slots |
| `romfs.lisp` | the game's RomFS: its `romfs.bin` read in place, or an image made from its `romfs/` folder (the header and tables here, each file's data read from its host file) |
| `files.lisp` | the file systems of folders: the saves (`/nx/save/<title>/<kind>`) and the SD card (`/nx/sdmc`) below the platform's file system root, their open files and directories |

The tables are fixed: 4096 RomFS folders and files, 64 KiB of their names,
256 KiB of RomFS tables, 16 file systems, 32 files and 16 directories open.
A RomFS past a limit is refused and said once; a table that is full
refuses the next open with OutOfHandles.

Not ported yet: the journal of a save (Commit has nothing to do), the
save's size and extra data, a read-only save that refuses writes, the
mods' and the update's RomFS laid over the game's. The kit binary does not
run the kernel and its services yet, so nothing calls `romfs-init` in it.

Tests: `horizon_fs` and `horizon_fs_run` (tests/sys/horizon,
src/sys/horizon/service/README.md).
