# Axis CRIS (`src/isa/cris`)

The 32-bit Axis Communications CRIS v10 / v32 little-endian RISC architecture (package `ISA.CRIS`), with canonical 16-bit base encodings generated from GNU binutils 2.44's `include/opcode/cris.h` and `opcodes/cris-opc.c` ([BINUTILS]) by `tools/isagen/cris.lisp`.

## Coverage

All 101 canonical instruction encodings generated from GNU binutils have complete declarative semantics (100% coverage):

* **Models** (`XSPE_CRIS_MODEL`, default `crisv32`):
  * `crisv32`: 91 instructions — CRISv32 (ETRAX FS): 16 GPRs with `ACR` in `r15`, 16 special registers (`p0..p15`) including 3-level 10-bit `CCS` stack (`rfe`/`sfe`/`rfg`/`rfn`), 16 support registers (`s0..s15`), `addc`/`mcp`, `addoq`/`addo-m`/`addi-acr`, `lapcq`/`lapc-d`, `bas`/`basc`/`jas`/`jasc`/`jump-p`, cache ops (`fidxd`/`fidxi`/`ftagd`/`ftagi`), `halt`, ascending `movem`, and 1-instruction branch/jump delay slots.
  * `crisv10`: 74 instructions — CRISv10 (ETRAX 100 LX): `PC` in `r15`, `CCR` in `p5`, addressing prefixes (`bdap-q`/`bdap-m`/`biap`/`dip`) with side-effect assignment and 3-operand mode, `mstep`, `bound-m`, non-delayed `jump-r`/`jump-m`, `rbf`/`sbfs`, and descending `movem`.
* **State (`state.lisp`)**: 16 GPRs, 16 special registers, 16 support registers, full `CCS`/`CCR` flags (`X N Z V C I U P R S M Q`), extended arithmetic (`X` flag carry/borrow/chained-Z), 1-instruction delay slots, and v10 prefix state.

## Regenerating encodings

Configure with `-DXSPE_REGEN=ON` and run:

```sh
cmake --build build --target cris-regen
ctest --test-dir build -R cris_regen
```

## Files

* `package.lisp`, `state.lisp`, `defcris.lisp`: package, state struct (GPRs, SRs, banked SUPRs, I/D TLBs, CCS/KSP), `defregs`/`defcontrol`/`defmem`/`defexceptions`, `defcrisenc`/`defcris`.
* `mmu.lisp`: CRISv32 I-MMU & D-MMU (`SRS=1/2`: `R_MMU_CONFIG`, `R_MMU_KBASE_LO/HI`, `R_MMU_CAUSE`, `R_TLB_SELECT`, `R_TLB_HI`, `R_TLB_LO`, 64-entry 8 KiB TLBs) and virtual memory operands.
* `exc.lisp`: EBP/IBR vector table dispatch (NMI, MMU refill/protection, privileged/illegal, BREAK 0..15, external IRQs), CCS stack entry, `cris-rfb` and `cris-reset`.
* `model/{crisv32,crisv10}.lisp`: CRISv32 and CRISv10 model definitions.
* `gen/opcodes.lisp`: generated encoding table (`tools/isagen/cris.lisp`).
* `alu.lisp`, `mem.lisp`, `flow.lisp`: instruction semantics.
* `exec.lisp`, `enc.lisp`, `asm.lisp`, `cost.lisp`: decoder, delay-slot/prefix executor, run-time encoders, compile-time assembler, generic CPU cost model.
