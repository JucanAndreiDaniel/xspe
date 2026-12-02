# Cell PPU FPU and VMX

The sources are PowerISA 2.02 Book I (the FPU), the AltiVec PEM (VMX) and the Cell BE handbook. The files of the
project are `src/isa/ppc/fpu.lisp`, `vmx.lisp`, `model/cell.lisp`, `src/core/float.lisp` (`docs/float.md`) and the
README. This file marks the behavior that RPCS3 documents (read as facts). *(uncertain)* marks an open question.

## Contents

1. FPU registers and FPSCR
2. Rounding, single precision, fused operations
3. NaNs, infinities, denormals
4. Conversions and compares
5. Estimates (`fres`, `frsqrte`)
6. VMX registers, lanes and VSCR
7. VMX integer: modulo, saturation, pack and unpack, permutes
8. VMX float: rounding, NJ, fused multiply-add, estimates
9. Vector loads and stores, with the Cell additions
10. How xspe implements them, and notes for the host

## 1. FPU registers and FPSCR

32 FPRs hold IEEE doubles. They also hold single-precision values, in double format. The FPSCR has 32 bits (MSB-0):

| Bits | Field |
| --- | --- |
| 0 FX, 1 FEX, 2 VX, 3 OX | summary: an exception, an enabled exception, an invalid operation, overflow |
| 4 UX, 5 ZX, 6 XX | underflow, zero divide, inexact (sticky) |
| 7..12 | VXSNAN VXISI VXIDI VXZDZ VXIMZ VXVC (the causes of an invalid operation) |
| 13 FR, 14 FI | fraction rounded, fraction inexact (last operation) |
| 15..19 FPRF | the class of the result, and FPCC (C, <, >, =, ?) |
| 21..23 | VXSOFT VXSQRT VXCVI |
| 24 VE, 25 OE, 26 UE, 27 ZE, 28 XE | the enable bits |
| 29 NI | non-IEEE mode |
| 30..31 RN | rounding: 0 nearest, 1 toward 0, 2 +inf, 3 −inf |

Games run with all exceptions disabled, so the enable bits are always 0 in practice. With the exceptions disabled,
xspe calculates the sticky bits, FR, FI and FPRF exactly. The enabled exceptions and NI mode are TODO. The record
forms (`fadd.`) copy FX FEX VX OX into `CR1`. `mffs`, `mtfsf`, `mtfsfi`, `mtfsb0`, `mtfsb1` and `mcrfs` read or
write the FPSCR.

## 2. Rounding, single precision, fused operations

- The opcode 63 operations round to double. The opcode 59 operations (`fadds`, `fmuls`, `fdivs`, `fmadds` and the
  others) calculate the exact result and round it **one time** to single precision under RN. Then they store it in
  double format.
- A double add and then a round to single is a double rounding. It gives a different result in rare cases.
  - For add, subtract, multiply, divide and square root of single inputs, it is exact. The reason is that double
    has more than 2·24+2 bits.
  - It is not exact for fused operations or for inputs that single format cannot hold.
  - xspe calculates in double precision with rounding to odd, and then rounds to single (`fp-round-op`). Rounding to
    odd with two or more extra bits makes the second rounding exact, in all modes (`[BOLDO08]`).
- `fmadd`, `fmsub`, `fnmadd` and `fnmsub` (and their `s` forms) do **fused** operations: one rounding. `fnmadd` is
  −(a·c + b), but the CPU does *not* change the sign of a NaN result.
- `frsp` rounds to single under RN. An overflow gives ±inf or the maximum value, as RN selects. A tiny value gives a
  denormal or 0.
- `fsel frt, fra, frc, frb` is `fra ≥ 0.0 ? frc : frb`. A NaN selects frb, and −0 counts as ≥ 0. It has no
  exceptions. Compilers use it for min and max with no branch.
- The Cell PPU has the optional square root, and xspe defines `fsqrt` and `fsqrts`. *(Uncertain: if a game gets
  an illegal instruction here, check again.)*
- `fmr`, `fneg`, `fabs` and `fnabs` are bit operations. They do not make a NaN quiet, and they have no exceptions.

## 3. NaNs, infinities, denormals

- An invalid operation gives the default QNaN `0x7FF8000000000000`.
- NaN propagation (Book I): the result is the first NaN of **frA, frB, frC**, in that order, made quiet. The CPU
  sets the quiet bit of an SNaN. For `fmul`, the operands are A and C, so the order is A, then C. xspe follows this.
- A single-precision operation on a NaN operand gives the high bits of the NaN in single format. It cuts the payload.
- With NI = 0 (IEEE mode), the CPU supports denormals fully. NI = 1 lets the hardware set them to zero. On the Cell,
  the effect of NI is specific to the implementation *(uncertain: xspe has NI mode as TODO)*.

## 4. Conversions and compares

- `fctiw`, `fctiwz`, `fctid`, `fctidz` convert to a signed integer (with RN or toward zero).
  - A value out of range saturates to `0x7FFFFFFF` or `0x80000000` (or the 64-bit values).
  - A NaN gives `0x80000000` (`0x8000000000000000`) and sets VXCVI.
  - The word forms put the result in the low word. Book I does not define the high word. On the `cell` model
    (`:fctiw-sext`), xspe extends the sign of the word into the high word, as a PS3 does. On other models, the high
    word is `(undefined 32)`.
- `fcfid` converts a signed 64-bit integer to double, rounded under RN.
- `fcmpu` and `fcmpo` set a CR field and FPCC: LT GT EQ UN. `fcmpo` also sets VXVC on a QNaN. `−0 == +0`.
- There are no unsigned conversions. Compilers use sequences of instructions. An emulator must not change them into
  unsigned conversions of the host without a check of the edge cases.
- Book I does not define the high word of `mffs`, and xspe gives `(undefined 32)`.

## 5. Estimates

- `fres` (reciprocal estimate, single) and `frsqrte` (reciprocal square root estimate): the architecture gives only
  a limit for the error. The older books give ≤ 1/256 relative for `fres` and ≤ 1/32 for `frsqrte`.
- The Cell gives values from tables. xspe has them under the model feature `:estimate-tables` (`fpu.lisp`). `fres`
  uses the 7 fraction bits below the first 1 bit. `frsqrte` uses 3 of these bits and the parity of the exponent. The
  values are as a PS3 gives them, and the tables are as RPCS3 lists them.
- Code that does one Newton–Raphson step after the estimate does not see the difference. Code that uses the raw
  estimate (the physics or the culling of some games) can give different results.
- For a new estimate, find the table in a hardware trace or a documented source, and write where it came from. Do
  not invent one.

## 6. VMX registers, lanes and VSCR

- 32 VRs of 128 bits. The elements have **big-endian** numbers: element 0 is the most significant (the lowest
  address). In xspe, `lane-be`, `set-lane-be` and `vlanes-be` use the same order. The canonical core forms
  (`lane-le` and the others) number lane 0 as the least significant. `vmap` works lane by lane.
- VSCR (32 bits): `NJ` (non-Java) is at MSB-0 bit 15 (LSB-0 bit 16, the field `nj`). `SAT` is at MSB-0 bit 31
  (LSB-0 bit 0, the field `sat`). `mfvscr` puts VSCR in the low word of VD (the rest is 0). `mtvscr` takes the low word of
  VB.
- The initial value: RPCS3 starts PPU threads with NJ = 1. This fact comes from its `PPUThread.h`. xspe does the same for
  the threads that it makes (`ppu-thread-setup-cpu`). But `ldr-boot` leaves the VSCR of the primary thread at 0
  *(open question: confirm the real initial value, and make the two agree)*.

## 7. VMX integer

- The modulo forms are `vaddubm`, `vadduhm`, `vadduwm`, `vsububm` and the others.
- The forms with saturation clamp the result. They set **`VSCR[SAT]`, which is sticky** until `mtvscr` clears it.
  These forms are `vaddubs`, `vaddsbs`, `vaddshs`, `vaddsws`, `vsub*s`, `vmhaddshs`, `vmsumshs`, `vsumsws`, `vsum2sws`, `vsum4*s`,
  the packs `vpk*ss` and `vpk*us`, `vctsxs`, `vctuxs`.
- `vavg*` round up. Each of `vmax*` and `vmin*` has a signed form and an unsigned form. `vcmp*` make lanes of all ones or all zeros.
  The `.` form sets `CR6` (bit 0: all lanes true, bit 2: all lanes false).
- Multiplies: `vmule*` and `vmulo*` use the even or the odd lanes (the even lanes are 0, 2 and so on, in big-endian
  order). Also `vmladduhm`, `vmsum*` and `vmhraddshs` (the high half, rounded).
- Shifts and rotates take a count for each lane, modulo the lane width (`vslw`, `vsraw`, `vrlw` and the others).
  `vsl` and `vsr` shift all 128 bits by 0 to 7 bits (each byte must hold the same count). `vslo` and `vsro` shift by
  full bytes.
- Permutes:
  - `vperm vd, va, vb, vc`: each result byte is byte `vc[i] & 31` of the 32-byte `va‖vb`.
  - `vsldoi` gives the bytes `sh..sh+15` of `va‖vb`.
  - `vsel` selects bit by bit with vc.
  - Also `vmrgh*`, `vmrgl*`, `vsplt*`, `vspltis*` (signed 5-bit immediates), `vpk*`, `vupkh*` and `vupkl*` (unpack
    with sign extension), and `vupkhpx` and `vupklpx` for 1:5:5:5 pixels.
- `lvsl` and `lvsr` make the permute control for an unaligned access from the low 4 bits of the EA. The classic
  unaligned load is `lvx; lvx; lvsl; vperm`.

## 8. VMX float

- Four f32 lanes. **Round to nearest even only**, except `vrfin`, `vrfiz`, `vrfip` and `vrfim`, which round to an
  integer in their direction. **No exception flags**, and no effect on the FPSCR.
- **NJ = 1 (non-Java mode)**: the CPU reads a denormal input as a zero of the same sign. It also sets a denormal
  result to a zero of the same sign. With NJ = 0, denormals follow IEEE. PS3 software runs with NJ = 1.
- NaN results: the first NaN of vA, vB, vC (in that order), made quiet. An invalid operation gives `0x7FC00000`.
  xspe follows this.
- **`vmaddfp` is a fused multiply-add** (a·c + b, one rounding), and **`vnmsubfp`** is −(a·c − b). There is no
  `vmulfp`. Compilers use `vmaddfp vd, va, vc, v(−0.0)` for a multiply. An addend of −0.0 keeps the sign of a −0
  product, and +0.0 does not.
- The estimates: `vrefp` (reciprocal, ≤ 1/4096 relative error), `vrsqrtefp` (≤ 1/4096), `vexptefp` (2^x) and
  `vlogefp` (log2). The architecture gives only a limit for their error.
  - xspe gives the correctly rounded value for `vrefp` and `vrsqrtefp`. The values of the Cell are TODO (a model
    feature when someone knows them).
  - xspe does not define `vexptefp` and `vlogefp` yet: they are illegal.
  - RPCS3 documents special cases for these under NJ (facts in the comments of its interpreter).
- Conversions: `vcfsx` and `vcfux` convert an integer to a float, scaled by 2^−uimm. `vctsxs` and `vctuxs` convert a
  float to an integer, scaled by 2^uimm, with saturation. A NaN gives 0, and saturation sets SAT. `vcmpbfp` is the
  bounds compare.

## 9. Vector loads and stores

- `lvx` and `stvx` (and `lvxl` and `stvxl`, with an LRU hint) ignore the low 4 bits of the EA. Thus they always use
  16-byte alignment.
- `lvebx`, `lvehx` and `lvewx` load one element into its natural lane. Book I does not define the other lanes, and
  xspe leaves them unchanged. `stvebx`, `stvehx` and `stvewx` store one element.
- **The Cell additions** (the model feature `:vmx-left-right`):
  - `lvlx` and `lvlxl` load the bytes from the EA to the end of its 16-byte block into the *left* (high) bytes. The
    other bytes are zero.
  - `lvrx` and `lvrxl` load the bytes *before* the EA in its block into the *right* (low) bytes.
  - `lvlx(ea) | lvrx(ea + 16)` is an unaligned load.
  - `stvlx` and `stvrx` (and their `l` forms) are the stores. They store only the bytes in the block.
  - Compilers for the PS3 use them for unaligned vector access. Other AltiVec chips do not have them.

## 10. The xspe implementation and notes for the host

- Core's IEEE primitives do the arithmetic (`src/core/float.lisp`, `docs/float.md`: `fadd`, `ffma`, `fcvt`, `fflags`
  and the others). They work on bit patterns, in all rounding modes.
- `fpu.lisp` and `vmx.lisp` add the PowerPC rules around them. These are the NaN order, the kinds of VX*, FR,
  single precision through rounding to odd, and NJ as `fdaz` and `fftz`. The results are exact and the same in ECL and in C. They do
  not depend on the FPU of the host.
- `vmx.lisp` writes the lanes with `vmap` over `v128` values, and a lane by its number with `lane-be`. The float
  lanes use `defvf3` and `vf-op`, which apply the NJ flush and the VMX NaN rule.
- On x86-64:
  - SSE and AVX arithmetic is IEEE round to nearest.
  - MXCSR FTZ+DAZ is close to NJ = 1. It flushes for each instruction, as VMX does for single operations.
  - The NaN propagation of x86 is different from the two PowerPC rules. On x86, the result is the NaN of the first
    operand, and the default NaN is `0xFFC00000` (sign set). Thus the paths that make NaNs need corrections if the bits are
    visible.
  - `vmaddfp` needs FMA3 (`vfmadd231ps`) to be exact. With no FMA, the result of two roundings is different in the
    last bit for some inputs. The same applies to the scalar double `fmadd`.
- Lane order: x86 lane 0 is the least significant. The x86 description gives `x86-lane` (it is `lane-le`). A vector
  load with a byte reversal brings guest data into the host order. Use `pshufb` with a mask that reverses the
  bytes, or `movbe` for scalars.
