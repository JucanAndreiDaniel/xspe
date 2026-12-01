# src/sys/ps3 - the PlayStation 3

The kit's first machine ([docs/design.md](../../../docs/design.md), "Guests,
hosts and machines").

| File | Contents |
|---|---|
| `machine.cmake` | the machine for `src/files.cmake` (`XSPE_MACHINE=ps3`): its guest ISAs (`ppc`, the Cell PPU as the PowerPC model `cell`; `spu`; `rsx`) and its areas, in load order |
| `files.cmake`, `present.lisp` | the machine's glue to generic areas: the RSX's events (`rsx-event`) to the presenter (`src/present`) |
| `lv2/` | the HLE firmware: LV2 syscalls, the scheduler, the sce/cell libraries (`SYS.PS3.LV2`, [lv2/README.md](lv2/README.md)) |
| `loader/` | SELF/NPDRM, the key tables, PARAM.SFO, the PPU ELF's parameters and imports, the disc's region table and decryption, boot (`SYS.PS3.LOADER`, [loader/README.md](loader/README.md)) |

The file formats it shares with other machines (ELF64, ISO 9660, AES,
inflate, SHA-1) are `src/lib`'s; its CPUs and GPU are `src/isa`'s. Tests:
`tests/sys/ps3/{lv2,loader,auto}`.
