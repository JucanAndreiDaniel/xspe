<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/cy200: CDC Cyber 200 / Model 205

Declarative description of the Control Data Cyber 200 / Model 205 (STAR-100 lineage) 64-bit
scalar and memory-to-memory vector ISA (`[C205HR]`, publication 60256020 rev. C). Package
`:isa.cy200`, model `cy205`.

## Architected state

- **256 × 64-bit register file (`R0`–`R255`)**, with `R0` hardwired zero. Registers hold 64-bit
  integers, 32-bit halfwords, IEEE binary32/64 floats, 48-bit bit addresses, or 64-bit vector
  descriptors (`bits [63:48]` = 16-bit element count `L`, `bits [47:0]` = 48-bit base bit address
  `B`).
- **48-bit bit-addressed `P` (Program Counter)** and `NP` (big-endian bit 0 = MSB of 64-bit word;
  32-bit scalar instructions advance `P` by 32 bits, 64-bit vector instructions by 64 bits).
- **Monitor mode (`mon`), Data Flag (`df`), Page Table Base (`ptb`), Fault Address (`faddr`),
  and exception state (`exc`, `exc-code`)**.

## Instruction formats and groups

Big-endian, 32-bit parcel aligned mixed 32-bit scalar (`0x00`–`0x7F`) and 64-bit memory-to-memory
vector (`0x80`–`0xFF`) encodings:

- **32-bit scalar (`f:8 r:8 s:8 t:8` and `f:8 r:8 i:16`)**: `NOP`, `HALT`, `EXJ`, `CPY`,
  `MKDESC`, 64-bit and 32-bit integer arithmetic (`ADD64`/`SUB64`/`MUL64`/`DIV64`,
  `ADD32`/`SUB32`/`MUL32`/`DIV32`), logical/shift/bit-count (`AND64`/`OR64`/`XOR64`/`NOT64`,
  `SHL64`/`SHR64`/`SAR64`/`POP64`/`CLZ64`), scalar IEEE binary64/32 floats (`FADD64`/`FSUB64`/
  `FMUL64`/`FDIV64`/`FCVTIF`/`FCVTFI`/`FADD32`/`FMUL32`), bit-addressed indexed loads and stores
  (`LD64`/`ST64`/`LD32`/`ST32`/`LDB`/`STB`/`LDBIT`/`STBIT`), immediates (`ENT`/`ENTHI`/`ADDI`),
  and branches/jumps (`BR`/`BEQ`/`BNE`/`BLT`/`BGE`/`JMPR`).
- **64-bit memory-to-memory vector (`f:8 g:8 x:8 a:8 y:8 b:8 z:8 c:8`)**: `VADD`, `VSUB`, `VMUL`,
  `VFADD`, `VFSUB`, `VFMUL`, `VAND`, `VOR`, `VXOR`, `VMOV`, `VCMP` (generates bit-addressed
  control vectors), `VGATH`, `VSCAT`, `VCOMP` (sparse vector compress), and `VSUM` (masked sum
  reduction). All vector instructions honour control-vector bit-masking (`+vg-mask+`,
  `+vg-mask-zero+`), scalar broadcast (`+vg-bcast-a+`, `+vg-bcast-b+`), 32/64-bit widths
  (`+vg-half+`), and **strict sequential element store order** (`0..L-1`).

## Layout

| File | Role |
|---|---|
| `files.cmake` | Model selection (`XSPE_CY200_MODEL`), optional paged MMU bus (`XSPE_CY200_BUS`), load order |
| `package.lisp` | `:isa.cy200` package and exports |
| `model/cy205.lisp` | `cy205` processor model declaration |
| `state.lisp` | `defisa`, `cy200` struct, `defregs` (`R0` zero), `defcontrol`, `defexceptions`, descriptor helpers |
| `bus.lisp` | `notinline` paged virtual-memory hooks enabled when `XSPE_CY200_BUS=ON` |
| `mmu.lisp` | 16-entry Associative Page Table (APT), Space Table walker, space/bounds & R/W/X protection, bit-addressed memory |
| `sys.lisp` | Monitor/Job 264-word Invisible Exchange (`cy200-exchange`), Data Flag traps, 16 I/O station channels, interval timer |
| `ops.lisp` | 32-bit scalar `definsn` encodings and semantics |
| `vec.lisp` | 64-bit memory-to-memory vector & control-vector `definsn` encodings and semantics |
| `exec.lisp` | `define-decoder`, `define-executor`, `cy200-fetch`, `cy200-reset`, `cy200-step`, `cy200-step-sys`, `cy200-run`, `cy200-run-sys` |
| `enc.lisp` | Run-time per-instruction encoders (`cy200-enc/*`) and big-endian 32-bit parcel emitter |
| `asm.lisp` | Compile-time two-pass assembler (`cy200-assemble`, bit-addressed origins and labels) |
| `cost.lisp` | Generic CPU cost model pricing |

## Tests

In every build (`tests/isa/cy200/tests.cmake`): `cy200_enc`, `cy200_sem`, `cy200_vec` (control-vector
bit-masking, `VCMP`, `VGATH`, `VSCAT` strict store-order aliasing test, `VCOMP` compress, `VSUM`),
and `cy200_prog` / `lower_cy200` (evaluated and lowered to C).
