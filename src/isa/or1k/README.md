# OpenRISC 1000 (`src/isa/or1k`)

Package `ISA.OR1K`: the 32-bit big-endian OpenRISC 1000 architecture ([OR1KARCH]), with all 141 canonical encodings generated from GNU binutils 2.44's `opcodes/or1k-desc.c` and `opcodes/or1k-opc.c` ([BINUTILS]) by `tools/isagen/or1k.lisp`.

## Coverage

All 141 canonical encodings have full semantics (100% coverage):

* **ORBIS32** (97 instructions): integer arithmetic with `SR.CY`/`SR.OV`/`SR.OVE` range exceptions, shifts/rotates, `l.ff1`/`l.fl1`, sign/zero extensions, `l.cmov`, 64-bit `MAC` (`l.mac`/`l.maci`/`l.macu`/`l.msb`/`l.msbu`/`l.macrc`/`l.muld`/`l.muldu`), all 20 `l.sf*` comparisons, big-endian loads/stores, LL/SC atomics (`l.lwa`/`l.swa`), `l.movhi`, `l.adrp`, `l.mfspr`/`l.mtspr`, jumps/branches, `l.rfe`, `l.sys`, `l.trap`, barriers and `l.cust1..8`.
* **ORFPX32** (22 instructions): IEEE 754 single-precision arithmetic, `lf.rem.s`, `lf.madd.s`, int/float conversions, all 13 ordered/unordered `lf.sf*.s` comparisons, `FPCSR` rounding modes and accrued flags.
* **ORFPX64A32** (22 instructions): IEEE 754 double-precision arithmetic, conversions and comparisons over 32-bit GPR pairs with offset bits (`rdoff`/`raoff`/`rboff`).
* **System mode** (`mmu.lisp`, `sys.lisp`, `exc.lisp`): Group 0/1/2/5/9/10 SPRs (`VR`, `UPR`, `CPUCFGR`, `DMMUCFGR`, `IMMUCFGR`, `SR`, `EPCR`, `EEAR`, `ESR`, `EVBAR`, `PICMR`, `PICSR`, `TTMR`, `TTCR`, `DMMUCR`/`IMMUCR`, `DTLBMR`/`TR`, `ITLBMR`/`TR`), 64-entry DMMU/IMMU TLBs with 2-level hardware page-table walk, PIC interrupts, 4-mode Tick Timer, supervisor checks on `l.mfspr`/`l.mtspr`/`l.rfe`, and exception vector dispatch (`#x100`..`#xE00`).
* **Models** (`XSPE_OR1K_MODEL`, default `or32`):
  * `or32`: classic 1-instruction branch delay slot (`l.jal`/`l.jalr` link `pc + 8`).
  * `or32nd`: no-delay-slot variant (`l.jal`/`l.jalr` link `pc + 4`, branches take effect immediately).

## Regenerating encodings

Configure with `-DXSPE_REGEN=ON` and run:

```sh
cmake --build build --target or1k-regen
ctest --test-dir build -R or1k_regen
```
