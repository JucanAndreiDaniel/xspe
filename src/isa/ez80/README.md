# Zilog eZ80 (`src/isa/ez80`)

## Index

* [Architecture and models](#architecture-and-models)
* [Opcode table generation (`tools/isagen/ez80.lisp`)](#opcode-table-generation-toolsisagenez80lisp)
* [Files](#files)
* [Tests](#tests)

## Architecture and models

`ISA.EZ80` models the Zilog eZ80 8/16/24-bit CPU (`[EZ80UM]`, used in the
TI-84 Plus CE and embedded eZ80 systems), covering all **839** canonical
opcodes across all five opcode pages (`main`, `CB`, `ED`, `DD`, `FD`, plus
`DD CB`/`FD CB` indexed bit/rotate operations):

* **Dual addressing modes:** 24-bit **ADL** mode (`SPL` stack pointer,
  24-bit `BC`/`DE`/`HL`/`IX`/`IY`/`PC` and 3-byte immediates/transfers) and
  16-bit **Z80** mode (`SPS` stack pointer, `{MBASE, addr16}` addressing,
  2-byte immediates/transfers).
* **Per-instruction suffix overrides:** `.SIS` (`40h`), `.LIS` (`49h`),
  `.SIL` (`52h`), and `.LIL` (`5Bh`) override operand width (`L`) and
  immediate/target mode (`IL`) cleanly, including `MADL` mixed-mode
  `CALL`/`RET`/`RST` transitions (`STMIX`/`RSMIX`).
* **eZ80 extensions:** `LEA`, `PEA`, `MLT`, `TST`, `TSTIO`, `IN0`/`OUT0`,
  `LD MB,A`/`LD A,MB`, `LD I,HL`/`LD HL,I`, 16/24-bit indirect loads/stores
  `LD rr,(HL)`/`LD (HL),rr`/`LD rr,(IX+d)`/`LD (IX+d),rr`/`LD rr,(IY+d)`/`LD (IY+d),rr`,
  `SLP`, and extended block I/O (`INIM`/`INDM`/`INIMR`/`INDMR`,
  `OTIM`/`OTDM`/`OTIMR`/`OTDMR`, `INI2`/`IND2`/`INI2R`/`IND2R`,
  `OUTI2`/`OUTD2`/`OTI2R`/`OTD2R`, `INIRX`/`INDRX`/`OTIRX`/`OTDRX`).

Two models are provided under `src/isa/ez80/model/` (`XSPE_EZ80_MODEL`,
default `ez80adl`):

| Model | Reset mode | Active stack pointer | Address formation |
|---|---|---|---|
| `ez80adl` | ADL (`ADL = 1`) | `SPL` (24-bit) | 24-bit linear |
| `ez80z80` | Z80 (`ADL = 0`) | `SPS` (16-bit) | `{MBASE, addr16}` |

## Opcode table generation (`tools/isagen/ez80.lisp`)

`src/isa/ez80/gen/opcodes.lisp` is generated, never hand-edited.
`tools/isagen/ez80.lisp` parses GNU binutils' `opcodes/z80-dis.c`
(`GPL-3.0-or-later`, pinned in `cpmfile.json`, `[BINUTILS]`), filtering
`opc_main[]`, `cb1_str[]`/`cb2_str[]`, `opc_ed[]`, and `opc_ind[]` to the
eZ80 instruction set (`256 main + 256 CB + 135 ED + 96 DD + 96 FD = 839`
opcodes).

To regenerate `gen/opcodes.lisp` and verify no drift:

```sh
cmake -B build -DXSPE_REGEN=ON -DXSPE_ENABLE_TESTING=ON
cmake --build build --target ez80-regen
ctest --test-dir build -R ez80_regen
```

## Files

| File | Role |
|---|---|
| `package.lisp` | `:isa.ez80` package exports |
| `model/ez80adl.lisp`, `model/ez80z80.lisp` | ADL-reset and Z80-reset CPU models |
| `state.lisp` | 5 `defisa` pages, `ez80` struct, ADL/Z80/MBASE addressing, `SPL`/`SPS`/`MADL` stack helpers, `RST.L`/`RST.S`, overridable 16-bit I/O hooks |
| `sys.lisp` | NMI (`#x000066`), maskable `IM 0/1/2` (24-bit `IVECT` table in ADL mode, 16-bit `{MBASE, I[7:0], vec}` in Z80 mode), MADL interrupt stacking, `ez80-reti-hook`/`ez80-irq-ack-hook` |
| `defez80.lisp` | `defez80*` table registries, operand macros, and `define-ez80-table` |
| `gen/opcodes.lisp` | Generated 839-opcode table (`tools/isagen/ez80.lisp`) |
| `sem.lisp` | Semantics for all 107 mnemonic families across all 839 opcodes |
| `exec.lisp` | Generated `definsn`s, 5 executors & decoders, `ez80-reset`, `ez80-step`, `ez80-run` |
| `asm.lisp` | Table-driven compile-time assembler supporting labels and `:sis`/`:lis`/`:sil`/`:lil` |
| `cost.lisp` | Instruction pricing under `core`'s `generic-cpu` model |
| `files.cmake` | Model selection (`XSPE_EZ80_MODEL`) and file list |

## Tests

`tests/isa/ez80/tests.cmake` registers:

* `ez80_enc` — verifies all 839 generated opcodes across all 5 tables (`256+256+135+96+96`) are defined, decoded accurately, and match hand-verified eZ80 byte encodings
* `ez80_sem` — verifies 24-bit ADL arithmetic/indexing, `.SIS`/`.LIS`/`.SIL`/`.LIL` suffixes, `MBASE`, `STMIX`/`RSMIX` mixed-mode `CALL`/`RET`, `LEA`, `PEA`, `MLT`, `TST`, `TSTIO`, `IN0`/`OUT0`, `LD rr,(HL)`/`(IX+d)`, `LD I,HL`/`HL,I`, `DAA`, `DD CB`/`FD CB`, `LDIR`, `CPIR`, `INI2`/`OUTI2`, `OTIM`/`OTIMR`, `INIRX`/`OTIRX`, and `SLP`
* `ez80_prog` / `lower_ez80` — assembled 24-bit ADL program using `MLT`, `LEA`, `PEA`, `LD rr,(IX+d)`, `DJNZ`, `CALL`/`RET`, and `.SIS` verified identically in `ctil --eval` and lowered C99
* `ez80_z80` — verifies `ez80z80` model (16-bit Z80 reset, `MBASE` addressing, `SPS`, and `.LIL` escape to 24-bit ADL)
* `ez80_cost` — verifies all 839 opcodes priced under `generic-cpu`
* `ez80_regen` (with `-DXSPE_REGEN=ON`) — checks `gen/opcodes.lisp` matches `tools/isagen/ez80.lisp`
