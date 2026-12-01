# Cell PPU FPU and VMX

Sources: PowerISA 2.02 Book I (FPU), the AltiVec PEM (VMX), the Cell BE handbook, the
project's `src/isa/ppc/fpu.lisp`, `vmx.lisp`, `src/core/float.lisp` (docs/float.md) and README. Behaviour that RPCS3
documents (read as facts) is marked as such; *(uncertain)* marks open questions.

## Contents

1. FPU registers and FPSCR
2. Rounding, single precision, fused ops
3. NaNs, infinities, denormals
4. Conversions and compares
5. Estimates (fres, frsqrte)
6. VMX registers, lanes and VSCR
7. VMX integer: modulo, saturate, pack/unpack, permutes
8. VMX float: rounding, NJ, fused multiply-add, estimates
9. Vector loads and stores, including the Cell additions
10. How xspe implements them; host mapping notes

## 1. FPU registers and FPSCR

32 FPRs hold IEEE doubles (single-precision values are kept in double format). FPSCR
(32 bits, MSB-0):

| Bits | Field |
|---|---|
| 0 FX, 1 FEX, 2 VX, 3 OX | summary: any exception, enabled exception, any invalid, overflow |
| 4 UX, 5 ZX, 6 XX | underflow, zero divide, inexact (sticky) |
| 7..12 | VXSNAN VXISI VXIDI VXZDZ VXIMZ VXVC (invalid-operation causes) |
| 13 FR, 14 FI | fraction rounded, fraction inexact (last op) |
| 15..19 FPRF | result class + FPCC (C, <, >, =, ?) |
| 21..23 | VXSOFT VXSQRT VXCVI |
| 24 VE, 25 OE, 26 UE, 27 ZE, 28 XE | enables |
| 29 NI | non-IEEE mode |
| 30..31 RN | rounding: 0 nearest, 1 toward 0, 2 +inf, 3 −inf |

Games run with every exception disabled; the enables are effectively always 0. xspe
computes the sticky bits, FR/FI and FPRF exactly with exceptions disabled; enabled
exceptions and NI mode are TODO. Record forms (`fadd.`) copy FX FEX VX OX into CR1.
`mffs`, `mtfsf`, `mtfsfi`, `mtfsb0/1`, `mcrfs` access it.

## 2. Rounding, single precision, fused ops

* Opcode 63 ops round to double; opcode 59 ops (`fadds`, `fmuls`, `fdivs`, `fmadds`,
  ...) compute the exact result and round **once** to single precision under RN, then
  store it in double format. Emulating `fadds` as a double add followed by a round to
  single is a double rounding and differs in rare cases (it is exact for add/sub/mul/div/
  sqrt of single inputs because double has more than 2·24+2 bits, but not for fused ops or
  inputs that are not single-representable).
* `fmadd`, `fmsub`, `fnmadd`, `fnmsub` (and `s` forms) are **fused**: one rounding.
  `fnmadd` = −(a·c + b) with the sign of a NaN result *not* flipped.
* `frsp` rounds to single under RN (overflow → ±inf or max depending on RN; tiny →
  denormal or 0).
* `fsel frt, fra, frc, frb`: `fra ≥ 0.0 ? frc : frb` (NaN selects frb; −0 counts as ≥ 0).
  No exceptions; compilers use it for branchless min/max.
* `fsqrt`/`fsqrts` are implemented on the Cell PPU *(the PPU implements the optional
  square root; if a game hits an illegal instruction here, re-check)*.
* `fmr`, `fneg`, `fabs`, `fnabs` are bit operations (no NaN quieting, no exceptions).

## 3. NaNs, infinities, denormals

* Default QNaN produced by an invalid operation: `0x7FF8000000000000`.
* NaN propagation (Book I): the result is the first NaN among **frA, frB, frC** in that
  order, quieted (an SNaN gets its quiet bit set). For `fmul` the operands are A and C,
  so the precedence is A then C. xspe follows this.
* Single-precision ops on a NaN operand return the NaN's top bits rounded to single
  format (payload truncated).
* With NI = 0 (IEEE mode) denormals are fully supported. NI = 1 allows the hardware to
  flush; on the Cell the effect of NI is implementation-specific *(uncertain; xspe
  leaves NI mode TODO)*.

## 4. Conversions and compares

* `fctiw`/`fctiwz`/`fctid`/`fctidz`: to signed integer (RN or toward zero). Out of
  range: saturate to `0x7FFFFFFF`/`0x80000000` (or the 64-bit equivalents); NaN →
  `0x80000000` (`0x8000000000000000`) with VXCVI. The word forms put the result in the
  low word; the high word is undefined (xspe: 0).
* `fcfid`: signed 64-bit integer → double, rounded under RN.
* `fcmpu`/`fcmpo` set a CR field and FPCC: LT GT EQ UN; `fcmpo` also flags VXVC on a
  QNaN. `−0 == +0`.
* No unsigned conversions exist; compilers use sequences that emulators must not
  "optimise" into host unsigned conversions without checking edge cases.

## 5. Estimates

* `fres` (single reciprocal estimate) and `frsqrte` (reciprocal square-root estimate):
  the architecture only bounds the error (`fres` ≤ 1/256 relative in the older
  books; `frsqrte` ≤ 1/32). The Cell returns specific table-based values. Code that does
  one Newton–Raphson step afterwards is insensitive; code that uses the raw estimate
  (some games' physics or culling) can produce different results.
* xspe currently returns the **correctly rounded** values (README TODO: "the Cell's
  estimate values"). If you need bit-exact estimates, find the Cell table from a hardware
  trace or a documented source and say where it came from. Do not invent one.

## 6. VMX registers, lanes and VSCR

* 32 VRs of 128 bits. Elements are numbered **big-endian**: element 0 is the most
  significant (lowest address). xspe's `lane`/`set-lane`/`vmap` use the same order.
* VSCR (32 bits): `NJ` (non-Java) at MSB-0 bit 15 (= LSB-0 bit 16, xspe
  `vscr-nj`), `SAT` at MSB-0 bit 31 (LSB-0 bit 0). `mfvscr` puts VSCR in the low word of
  VD (rest 0); `mtvscr` takes the low word of VB.
* Initial value: RPCS3 starts PPU threads with NJ = 1 (fact from its `PPUThread.h`);
  xspe does the same for threads it creates (`ppu-thread-setup-cpu`), but `ldr-boot`
  leaves the primary thread's VSCR at 0 *(open question: confirm the real initial value
  and make both agree)*.

## 7. VMX integer

* Modulo forms (`vaddubm`, `vadduhm`, `vadduwm`, `vsububm`, ...), saturating forms
  (`vaddubs`, `vaddsbs`, `vaddshs`, `vaddsws`, `vsub*s`, `vmhaddshs`, `vmsumshs`,
  `vsumsws`, `vsum2sws`, `vsum4*s`, pack with saturation `vpk*ss`/`vpk*us`, `vctsxs`,
  `vctuxs`): saturation clamps and sets **`VSCR[SAT]`, which is sticky** until `mtvscr`
  clears it.
* `vavg*` round up; `vmax*`/`vmin*` signed/unsigned; `vcmp*` produce all-ones/all-zeros
  lanes, with the `.` form setting CR6 (bit 0: all lanes true, bit 2: all false).
* Multiplies: `vmule*`/`vmulo*` even/odd lanes (even = lanes 0, 2, ... in big-endian
  order), `vmladduhm`, `vmsum*`, `vmhraddshs` (rounded high half).
* Shifts and rotates take per-lane counts modulo the lane width (`vslw`, `vsraw`,
  `vrlw`, ...). `vsl`/`vsr` shift the whole 128-bit register by 0..7 bits (the count must be
  the same in every byte), `vslo`/`vsro` by whole bytes.
* Permutes: `vperm vd, va, vb, vc`: each result byte = byte `vc[i] & 31` of the 32-byte
  concatenation `va‖vb`. `vsldoi` = bytes `sh..sh+15` of `va‖vb`. `vsel` = bitwise
  select by vc. `vmrgh*`/`vmrgl*`, `vsplt*`, `vspltis*` (5-bit signed immediates), `vpk*`,
  `vupkh*`/`vupkl*` (sign-extending unpack; `vupkhpx`/`vupklpx` for 1:5:5:5 pixels).
* `lvsl`/`lvsr` build the permute control for an unaligned access from the EA's low 4
  bits (the classic `lvx; lvx; lvsl; vperm` unaligned load).

## 8. VMX float

* Four f32 lanes, **round to nearest even only** (except `vrfin`, `vrfiz`, `vrfip`,
  `vrfim`, which round to integer in the given direction), **no exception flags**, no
  FPSCR interaction.
* **NJ = 1 (non-Java mode)**: denormal inputs are treated as zero of the same sign and
  denormal results are flushed to zero of the same sign. With NJ = 0 they are IEEE.
  PS3 software runs with NJ = 1.
* NaN results: the first NaN of vA, vB, vC (in that operand order) quieted; an invalid
  operation produces `0x7FC00000`. xspe follows this.
* **`vmaddfp` is fused** (a·c + b, one rounding) and **`vnmsubfp`** = −(a·c − b). There
  is no `vmulfp`: compilers emit `vmaddfp vd, va, vc, v(−0.0)` for a multiply (adding
  −0.0 preserves the sign of a −0 product, adding +0.0 would not).
* `vrefp` (reciprocal estimate, ≤ 1/4096 relative error), `vrsqrtefp` (≤ 1/4096),
  `vexptefp` (2^x estimate), `vlogefp` (log2 estimate): architecturally bounded estimates;
  the Cell's exact outputs are not in xspe yet (correctly rounded or TODO, see the
  README). RPCS3 documents special cases for these under NJ (facts available in its
  interpreter's comments).
* Conversions: `vcfsx`/`vcfux` (int → float scaled by 2^−uimm), `vctsxs`/`vctuxs`
  (float → int scaled by 2^uimm, saturating, NaN → 0, sets SAT). `vcmpbfp` bounds compare.

## 9. Vector loads and stores

* `lvx`/`stvx` (and `lvxl`/`stvxl` with LRU hint) ignore the low 4 bits of the EA: always
  16-byte aligned.
* `lvebx`/`lvehx`/`lvewx` load one element into its natural lane (the other lanes are
  undefined; xspe leaves them unchanged); `stvebx`/`stvehx`/`stvewx` store one.
* **Cell additions**: `lvlx`/`lvlxl` load from EA to the end of its 16-byte block into the
  *left* (high) bytes, zeros elsewhere; `lvrx`/`lvrxl` load the bytes *before* EA in its
  block into the *right* (low) bytes; `lvlx(ea) | lvrx(ea + 16)` is an unaligned load.
  `stvlx`/`stvrx` (and `l` forms) are the store counterparts, storing only the bytes that
  fall in the block. Compilers for the PS3 emit them for unaligned vector access; they
  are absent from other AltiVec chips.

## 10. xspe implementation and host notes

* core's IEEE primitives (`src/core/float.lisp`, docs/float.md: fadd, ffma, fcvt,
  fflags ... on bit patterns, every rounding mode) are the arithmetic; `fpu.lisp` and
  `vmx.lisp` write PowerPC's rules around them (NaN order, VX* kinds, FR, single
  precision through round to odd, NJ as fdaz/fftz). Results are exact and identical in
  ECL and C, independent of the host FPU.
* `vmx.lisp` defines lanes with `vmap` over `v128` values in big-endian lane order;
  `defvf` family for float lanes with NJ handling.
* On x86-64: SSE/AVX arithmetic is IEEE round-to-nearest; MXCSR FTZ+DAZ approximates
  NJ = 1 but flushes per instruction, matching VMX for single ops; x86 NaN propagation
  (first operand's NaN, default NaN `0xFFC00000` with the sign set) differs from both
  PowerPC rules, so NaN-producing paths need fix-ups if the bits are observable.
  `vmaddfp` needs FMA3 (`vfmadd231ps`) for exactness; without FMA the two-rounding result
  differs in the last bit for some inputs. Scalar double `fmadd` likewise.
* Lane order: x86 lane 0 is the least significant; the x86 description provides
  `x86-lane` to convert. A byte-reversed vector load (`pshufb` with a reversing mask, or
  `movbe` for scalars) brings guest data into host order.
