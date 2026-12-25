# src/isa/ns32k: the National Semiconductor NS32000 family

Package `ISA.NS32K`. One declarative description of the National Semiconductor
Series 32000 architecture (NS32032 and NS32532) [BINUTILS]. Each CPU model is a
`defmodel` (`model/<name>.lisp`) and its own 24-bit little-endian basic-header
ISA sharing one state struct (`ns32k-cpu`). The build loads the models listed in
`XSPE_NS32K_MODELS` (`ns32032` and `ns32532` by default).

| Model | CPU | FPU / MMU | Differences |
|---|---|---|---|
| `ns32032` | NS32032 | NS32081 FPU, NS32082 MMU | 309 instructions; NS32032 `lpr`/`spr` register map (`psr` = 11) |
| `ns32532` | NS32532 | NS32381 FPU, on-chip MMU & cache | All 318 instructions (`cinv`, `dot`/`poly`/`scalb`/`logb`); NS32532 `lpr`/`spr` map (`usp` = 11, `cfg` = 12, `psr` = 13, debug regs `1..4`) |

## Files

| File | Contents |
|---|---|
| `package.lisp`, `model.lisp`, `model/*.lisp` | Package exports, model family and `ns32032` / `ns32532` models |
| `state.lisp` | `ns32k-cpu` (`r0..r7`, `f0..f7`, `pc`, `npc`, `fp`, `sp0`, `sp1`, `sb`, `intbase`, `mod`, `psr`, `cfg`, `fsr`, `dbg`, `mmu`, 32-entry TLB, IRQ/NMI state, `mem`), physical memory hooks, PSR condition evaluation |
| `mmu.lisp` | NS32082 (24-bit VA, 512 B pages, `PTB0`/`PTB1`/`MSR`/`EIA`/`BPR0..1`) & NS32532 (32-bit VA, 4 KiB pages, `MCR`/`TEAR`/`IVAR0..1`) 2-level MMU, 32-entry TLB, `LMR`/`SMR`/`RDVAL`/`WRVAL` & cross-space `MOVSU`/`MOVUS` memory routing |
| `defns32k.lisp`, `gen/opcodes.lisp` | Encoding registry (`gen/opcodes.lisp` generated from GNU binutils `include/opcode/ns32k.h` by `tools/isagen/ns32k.lisp`) and `defns32k` |
| `addr.lisp` | All 32 general addressing modes (register, register-relative, memory-relative, immediate BE, absolute, external MOD, TOS, FP/SP/SB/PC memory space, and scaled indexing `[rN:b/w/d/q]`) |
| `alu.lisp` | Integer arithmetic, packed BCD (`addp`/`subp`), comparisons, logic, signed shifts/rotates, `mul`/`mei`/`div`/`mod`/`quo`/`rem`/`dei`, `ffs`, bit and bit-field operations (`tbit`/`sbit`/`cbit`/`ibit`/`ext`/`ins`/`exts`/`inss`/`cvtp`), `check`/`index`, and all 48 `s<cc>` instructions |
| `move.lisp` | `mov`/`movq`/`addr`, sign/zero-extending moves, cross-space `movsu`/`movus`, block `movm`/`cmpm`, string `movs`/`cmps`/`skps` (and translated variants), `save`/`restore`/`enter`/`exit`/`adjsp` |
| `flow.lisp` | All 16 conditional/unconditional branches, `bsr`/`ret`/`jsr`/`jump`/`acb`/`case`, module calls (`cxp`/`cxpd`/`rxp`), `lpr`/`spr`, `bicpsr`/`bispsr`, `setcfg`, MMU (`lmr`/`smr`/`rdval`/`wrval`), `cinv`, traps and `rett`/`reti` |
| `fpu.lisp` | IEEE 754 single (`f`) and double (`l`) arithmetic, comparisons, conversions (`mov*`, `round*`, `trunc*`, `floor*`), `lfsr`/`sfsr`, and NS32381 `dot`/`poly`/`scalb`/`logb` using `src/core/float.lisp` |
| `exc.lisp`, `sys.lisp`, `exec.lisp` | Hardware Series 32000 IDT (`0=INT, 1=NMI, 2=ABT, 3=SLV, 4=ILL, 5=SVC, 6=DVZ, 7=FLG, 8=BPT, 9=TRC, 10=UND, 14=DBG, 16..255=vectored`), external IRQ/NMI controller, `PSR.T`/`PSR.P` trace trap, per-model `step`/`run` and `step-sys`/`run-sys` |
| `enc.lisp`, `asm.lisp` | Header/displacement encoders, memory loader and two-pass test assembler |

## Regenerating encodings

Build with `-DXSPE_REGEN=ON` and run the target `ns32k-regen` to regenerate
`gen/opcodes.lisp` from GNU binutils `include/opcode/ns32k.h`.
