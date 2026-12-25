<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/cy180: CDC Cyber 180 Virtual State

Declarative description of the Control Data Cyber 180 64-bit Virtual State ISA (`[C180VS]`,
publication 60458890 rev. G, volume 2). Package `:isa.cy180`, model `cy180`.

## Architected state

- **16 × 64-bit `X` data registers** (`X0`–`X15`, two's complement integers and 64-bit floats).
- **16 × 48-bit `A` address registers** (`A0`–`A15`), holding 48-bit Process Virtual Addresses
  (PVA: 4-bit ring `[47:44]`, 12-bit segment `[43:32]`, 32-bit byte offset `[31:0]`). Pointer
  additions wrap the 32-bit byte offset within the PVA's ring and segment.
- **48-bit `P` (Program Address Register / PVA)** and fall-through `NP`.
- **Monitor/User state (`mon`), Processor Mode condition flags (`pm`: Z/N/C/V/FP), trap mask
  (`pmask`), condition latch (`tcond`), `asid`, trap/exchange PVA (`tpva`), dual-state flag
  (`state170`), and exception status (`exc`, `exc-code`)**.

## Instruction formats and groups

Big-endian, halfword-aligned mixed 16-bit (2-byte, opcodes `0x00`–`0x7F`, `OP:8 j:4 k:4`) and
32-bit (4-byte, opcodes `0x80`–`0xFF`, `OP:8 j:4 k:4 d:16`) encodings:

- Register copy, short/long immediate entry (`NOP`, `HALT`, `CPX`, `CPA`, `CPXA`, `CPAX`, `ENTP`,
  `ENTN`, `ENTL`, `MKPVA`, `ADDAI`).
- 64-bit integer and PVA arithmetic (`ADDX`, `SUBX`, `MULX`, `DIVX`, `REMX`, `NEGX`, `ADDA`,
  `SUBA`, `ADDXI`), comparisons (`CMPX`, `CMPU`, `CMPA`, `CMPXI`), logical/shift/bit-count
  (`ANDX`, `ORX`, `XORX`, `NOTX`, `SHLX`, `SHRX`, `SARX`, `ROTX`, `POPX`, `CLZX`, `SHLI`, `SHRI`,
  `ANDI`, `ORI`).
- Byte, halfword, 32-bit word, 64-bit word, and 48-bit pointer loads/stores (register-indirect
  `LBYT`/`SBYT`/`LHLF`/`SHLF`/`LWRD`/`SWRD`/`LX`/`SX`/`LA`/`SA` and base+displacement
  `LBYTD`/`SBYTD`/`LWRDD`/`SWRDD`/`LXD`/`SXD`/`LAD`/`SAD`).
- 64-bit floating-point core ops (`ADDFL`, `SUBFL`, `MULFL`, `DIVFL`, `CMPFL`, `CVTIF`, `CVTFI`).
- Control flow, call/return, and exchange/trap (`BRR`, `RET`, `RDP`, `RDPM`, `WRPM`, `EXCH`,
  `SYSC`, `BR`, `BEQ`, `BNE`, `BLT`, `BGE`, `BZ`, `BNZ`, `BCOND`, `CALL`, `CALLA`).

## Layout

| File | Role |
|---|---|
| `files.cmake` | Model selection (`XSPE_CY180_MODEL`), optional MMU bus (`XSPE_CY180_BUS`), load order |
| `package.lisp` | `:isa.cy180` package and exports |
| `model/cy180.lisp` | `cy180` processor model declaration |
| `state.lisp` | `defisa`, `cy180` struct, `defregs`, `defcontrol`, `defexceptions`, `defmem`, PVA helpers |
| `bus.lisp` | `notinline` PVA virtual-memory hooks enabled when `XSPE_CY180_BUS=ON` |
| `mmu.lisp` | Ring 1..15 protection, 16-bit Key/Lock access, Segment Descriptor & Page Table walker, 64-entry TLB |
| `sys.lisp` | Job/Monitor 40-word Process State Exchange (`cy180-exchange`), trap/interrupt vectors, interval clock |
| `ops.lisp` | All 16-bit and 32-bit `definsn` encodings and semantics |
| `exec.lisp` | `define-decoder`, `define-executor`, `cy180-fetch`, `cy180-reset`, `cy180-step`, `cy180-step-sys`, `cy180-run`, `cy180-run-sys` |
| `enc.lisp` | Run-time per-instruction encoders (`cy180-enc/*`) and big-endian halfword emitter |
| `asm.lisp` | Compile-time two-pass assembler (`cy180-assemble`) |
| `cost.lisp` | Generic CPU cost model pricing |

## Tests

In every build (`tests/isa/cy180/tests.cmake`): `cy180_enc` (encode/decode round-trip of every
instruction), `cy180_sem` (concrete semantics across integer, PVA, memory, float, branch, and
exchange/trap ops), `cy180_prog` / `lower_cy180` (assembled program evaluated and lowered to C).
