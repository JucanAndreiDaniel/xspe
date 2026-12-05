# Floating point: the IEEE primitives

Every float semantics of the kit, whatever the ISA (x86 SSE/AVX, the
PowerPC FPU and VMX, the SPU, SPIR-V, the RSX programs and
`src/core/shade.lisp`, the R5900 FPU, VU0 macro and VU micro, and any later
one), is written with **one set of primitives**, `src/core/float.lisp`
(package `CORE`). Each primitive is an IEEE 754-2019 operation [IEEE754],
exactly. What an ISA does differently is written as an explicit rule around
the primitive in the ISA's own file, so that matching two ISAs (isel, the
prover) compares their rules, and the primitive means the same everywhere.

## Values and formats

* Operands and results are **bit patterns** (unsigned integers), never CL
  floats: a float register holds bits everywhere in the kit. An operand
  must fit its format's width (wrap a wider register first: `(wrap 32 x)`).
* `fmt` is a constant keyword: `:f16` (binary16), `:bf16` (bfloat16), `:f32`
  (binary32), `:f64` (binary64), and the 680x0's extended format
  `:ext68k` with `:ext68k/24` and `:ext68k/53` (below). x87's extended
  format can come later, as one more rule set.
* A format is an encoding and a rounding (`*float-formats*`,
  `*float-format-rules*`). The encoding: the exponent and fraction widths,
  and whether the integer bit is stored. The rounding: the precision and
  the exponent range of a result. An interchange format rounds to its own.
  `:ext68k` (M68000PM 1.6.2) is 80 bits: sign, a 15-bit exponent, a stored
  integer bit and 63 fraction bits. Its exponent 0 is 2^-16383, not
  2^-16382: the integer bit may be 1 there, and a denormal is
  0.f * 2^-16383. An infinity's integer bit is 0. An unnormal operand (a
  stored integer bit of 0 above exponent 0) is read as its value; results
  are canonical. `:ext68k/24` and `:ext68k/53` have the same encoding, but
  round to binary32's or binary64's precision and exponent range (the
  680x0's rounding precision; Motorola's M68040 FPSP denormalizes at those
  thresholds). `:ext68k/sgl` rounds to single precision in the extended
  exponent range (FSGLMUL, FSGLDIV); `:ext68k/p53` to 53 bits there (a
  format whose values the extended format holds exactly). The VAX computes its formats with the DEC kit instead (below,
  "DEC's formats"). The Alpha's VAX G and D arithmetic also
  computes in `:ext68k/p53`, and its F arithmetic in `:ext68k/sgl`
  (`src/isa/alpha/vax.lisp`). `ffma` has no extended form: its exact product needs 2p
  bits.
* `rm`, the rounding mode, is a keyword or an expression of the state giving
  its code:

  | Keyword | Code | Rounding |
  |---|---|---|
  | `:rne` | 0 | to nearest, ties to even (roundTiesToEven) |
  | `:rna` | 1 | to nearest, ties away from zero (roundTiesToAway) |
  | `:rtz` | 2 | toward zero |
  | `:rup` | 3 | toward +infinity |
  | `:rdn` | 4 | toward -infinity |

  An ISA maps its own encoding to the code explicitly (MXCSR.RC, FPSCR.RN,
  FCSR...). A constant mode is resolved when the primitive expands.

## The primitives

| Form | Meaning |
|---|---|
| `(fadd fmt rm a b)`, `fsub`, `fmul`, `fdiv` | the correctly rounded result |
| `(fsqrt fmt rm a)` | the square root |
| `(ffma fmt rm a b c)` | `a*b+c` with one rounding (fusedMultiplyAdd) |
| `(frem fmt a b)` | the IEEE remainder `a - n*b`, `n` the integer nearest `a/b`, ties to even (exact) |
| `(fround-int fmt rm a)` | roundToIntegral in `rm` (exact result) |
| `(fmin fmt a b)`, `(fmax fmt a b)` | IEEE 754-2019 minimum/maximum: a NaN if either operand is one, -0 < +0 |
| `(fminnum fmt a b)`, `(fmaxnum fmt a b)` | IEEE 754-2008 minNum/maxNum [IEEE754R08]: a quiet NaN gives the other operand, a signaling NaN a NaN; -0 < +0 |
| `(fcvt to-fmt from-fmt rm a)` | format conversion |
| `(fcvt-to-int fmt rm a lo hi)` | the integer `a` rounds to in `rm`, saturated to `[lo, hi]` (constants, \|lo\|, \|hi\| < 2^126); 0 for a NaN |
| `(int-to-f fmt rm i)` | the integer `i` (any width up to 128 bits, signed as its type) in `fmt` |
| `(feq fmt a b)`, `(flt fmt a b)`, `(fle fmt a b)`, `(funord fmt a b)` | the quiet comparisons: 1 or 0 |
| `(fcmp-signals fmt pred a b)` | 1 if the signaling form of `pred` (`:eq :lt :le :unord`) raises invalid on `a`, `b`: when either is a NaN |
| `(fneg fmt a)`, `(fabs fmt a)`, `(fcopysign fmt a b)` | sign-bit operations: exact, no exceptions, NaNs included |
| `(fnan-p fmt a)`, `(fsnan-p fmt a)`, `(finf-p fmt a)`, `(fzero-p fmt a)`, `(fsubnormal-p fmt a)` | classification: `t` or `nil` |
| `(fsign fmt a)` | the sign bit, 0 or 1 |
| `(fquiet fmt a)` | the NaN `a` with its quiet bit set (payload kept) |
| `(fdefault-nan fmt)` | the kit's canonical quiet NaN: sign 0, the quiet bit only |
| `(fdaz fmt a)`, `(fftz fmt r)` | non-IEEE: a subnormal input read as a zero of its sign (denormals are zero), a subnormal result written as one (flush to zero) |
| `(fround-parts fmt rm sign exp sig)` | the exact value `(-1)^sign * sig * 2^exp` rounded to `fmt`: what an ISA computes exactly its own way (a scale, a decimal conversion) rounds as the primitives do |
| `(fsig fmt a)`, `(funit-exp fmt a)` | a finite `a` is `(-1)^sign * (fsig fmt a) * 2^(funit-exp fmt a)` |
| `(fcanon fmt a)` | `a`, exact, with its integer bit set where the exponent allows (an unnormal normalized); `a` in the other formats |
| `(finfinity fmt sign)` | the infinity of the sign |
| `(fflags op args...)` | the IEEE exceptions `op` raises on `args`, its own argument list, as a mask: invalid 1, divide-by-zero 2, overflow 4, underflow 8, inexact 16 (`+fflag-invalid+` ... `+fflag-inexact+`) |

`fflags` takes the primitive's own arguments: `(fflags fadd :f64 rm a b)`,
`(fflags frem :f64 a b)`, `(fflags fcvt :f32 :f64 rm a)`,
`(fflags fcvt-to-int :f64 rm a lo hi)`. A trailing `:tiny :after` (the
default) or `:tiny :before` says when underflow detects tininess (IEEE
754-2019, 7.5: x86 after rounding, PowerPC before). Underflow is raised for
a tiny and inexact result (the default, non-trapping, handling). Which
primitives raise what:

* invalid: a signaling NaN operand (every arithmetic primitive, the
  conversions, the quiet comparisons, the minimum and maximum), and the
  invalid operations (inf - inf, 0 * inf, 0/0, inf/inf, the square root of a
  negative number, `frem` of an infinity or by zero, `fcvt-to-int` of a NaN,
  an infinity or a value that rounds outside `[lo, hi]`);
* divide-by-zero: `fdiv` of a finite nonzero number by zero;
* overflow and underflow: the rounded operations;
* inexact: a rounded result that differs from the exact one;
  `fround-int`'s flags are roundToIntegralExact's (inexact when the value
  changed); `fcvt-to-int` out of range raises invalid only.

`ffma` of infinity times zero plus a quiet NaN does not raise invalid (IEEE
754-2019, 7.2 c, leaves it to the implementation; x86 does not).

### NaN results

A primitive whose IEEE result is a NaN returns `(fdefault-nan fmt)`. What an
ISA really returns for NaN operands (x86: the first source quieted; PowerPC:
frA, frB, frC in order; the SPU and the EE have no NaNs at all) is written
by the ISA around the primitive:

```lisp
(if (or (fnan-p :f64 a) (fnan-p :f64 b)) (x86-nan-result :f64 a b) (fadd :f64 rm a b))
```

### Non-IEEE arithmetic

Flush to zero (`fdaz`, `fftz`), clamping (the EE's and the VUs' +-MAX instead
of infinities, the SPU's single precision without infinities or NaNs),
truncation instead of rounding, estimates (fres, frsqrte, the VU tables) are
explicit rules around the primitives or functions of the ISA, never a private
soft float. Arithmetic that cannot be written as primitive + rule (the R5900
adder's one-ulp difference, its multiplier) stays its own exact function,
said so in its file with its reference.

### DEC's formats

DEC's F, D, G and H floating formats (the VAX, the PDP-11's FP11, the
Alpha's VAX formats) are not IEEE: no infinities, NaNs or denormals, a
hidden bit for 0.1f, a dirty zero, a reserved operand, a word-swapped
layout. They are one kit of their own, `src/core/decflt.lisp`, beside
the primitives, not a private soft float in each ISA: it describes the
formats (`:dec-f :dec-d :dec-g :dec-h`: layout, zeros, reserved operand,
exponent range, rounding `:round` or `:chop`) and computes `with-dec-arith`
(:add :sub :mul :div) and `with-dec-convert` exactly on integers, rounded
once by `dec-result`, which gives a status (`+dec-ok+`, `+dec-overflow+`,
`+dec-underflow+`). H's 113-bit significands multiply in 64-bit limbs.
Each ISA states its own rules around it: the VAX's reserved operand
fault, its overflow and underflow faults or traps (`src/isa/vax/fpu.lisp`).

## The reference implementation

The primitives are macros. Each expands, its format and constant rounding
mode resolved, to a call of an exact reference function on integers
(`ieee-add`, `ieee-mul`, `ieee-fma`, ... in `float.lisp`), parametrised by
the format as one integer (`float-desc`: the widths, the integer bit, the
rounding precision and range), a constant that ctil specialises and folds. An operand is unpacked to (sign,
exponent, significand), the exact result is formed (or one with a sticky bit
below enough guard bits: the aligned sum keeps at most 128 bits, the
quotient p+7 bits, the root p+3), and `ieee-round` rounds it in any mode,
with subnormals, overflow to infinity or to the largest finite value, and
the flags with either tininess rule. The algorithms are those of the
PowerPC soft float this replaces (`src/isa/ppc/sfp.lisp`), generalised to
every format. ECL and `ctil --eval` run the reference, so they agree by
construction.

## Lowering (ctil)

ctil recognizes the primitives by name (CORE's macros) before they expand
(`tools/ctil/src/lower.c`, `lw_ieee`). With a constant `:rne` and `:f32` or
`:f64`, `fadd` `fsub` `fmul` `fdiv` `fsqrt` `ffma` (C's `fmaf`/`fma`),
`fcvt` between f32 and f64 (f32 to f64 in any mode: it is exact), `int-to-f`
of an integer of at most 64 bits, and the quiet comparisons lower to the
inline functions of `ctilrt.h`: the C operation on the bits (`memcpy`), a
NaN result replaced by the default NaN. That is exact because the generated
C runs in the default rounding mode and is compiled without contraction:
`#pragma STDC FP_CONTRACT OFF` in `ctilrt.h` (clang), `-ffp-contract=off` on
every compile of generated C (the build's `add_compile_options`, and each
test script's own command line), and `FLT_EVAL_METHOD` 0 checked at compile
time. The x87 (a 32-bit x86 compiler without SSE2 math, `CTIL_X87`) keeps
results at another precision and range until a store. There, `ctilrt.h`
sets the precision control to 53 bits, stores each result at its type
(`rf32`, `rf64`; a single's second rounding is innocuous [FIGUEROA95]), and
makes a double product, quotient or fused multiply-add again in integers
where its result is tiny (two roundings at 53 bits and then at the
subnormal's width can differ) or, for `ffma`, always (the libm's `fma` is
not exact there). The CL float arithmetic of a description lowers through
the same functions (`rf32`, `rf64`, `dmul`, `ddiv`). Tests: `lower_x87`
and the `_i486` programs (tests/CMakeLists.txt).

`fadd` `fsub` `fmul` `ffma` `fdiv` `fsqrt` on `:f32` and `:f64`, and `fcvt`
from `:f64` to `:f32`, in the
other modes (a constant `:rtz`, `:rup` or `:rdn`, or a mode read from the
state), and their `fflags` in those modes and `:rne`, lower to `ctilrt.h`'s
`fdir` helpers, with the reference as the fallback the helper takes at run
time:

* the host's round to nearest even result `s` and the sign of the exact
  error `x - s` from an error-free transform: Fast2Sum for a sum, the fused
  multiply-add `fma(a, b, -s)` for a product, the remainders `a - s*b` and
  `a - s*s` (floats, so `fma` gives them exactly) for a quotient and a square
  root, and Boldo and Muller's ErrFma for a fused multiply-add
  [BoldoMuller11], which splits `x - s` into a sum whose inner part is exact;
  for a double as a single, the cast `s` and `x - s` itself, a double exactly
  (`s` is within half a unit of a single of `x`, and both are multiples of
  `x`'s unit in the last place);
* `s` moved one unit in the last place toward `x` where the mode rounds `x`
  to that neighbour: when `x > s` in `:rup`, `x < s` in `:rdn`, `|x| < |s|`
  in `:rtz`; and an exact zero sum made -0 in `:rdn` unless both operands
  are +0;
* the flags from the same parts: invalid from the operands of a NaN result,
  divide-by-zero for a finite nonzero number by zero, inexact from a nonzero
  error;
* the reference where the helper cannot be sure: a result at the largest
  finite value or past it (a directed mode may round past it), a product, a
  quotient or a root's operand under 2^(emin + p) (an error may fall below the
  subnormals, the result may be tiny; a tiny sum is exact and needs no bound),
  a quotient whose remainder may not be a float (a subnormal divisor, or the
  exponents of quotient and divisor summing under emin + p - 1), and for
  `ffma` a result under 2^(emin + p), a product or addend above
  2^(emax - 1), or ErrFma's intermediate sums under its Theorem 2's bounds;
  for the conversion a single at the smallest normal or under it.
  Inside those
  bounds nothing overflows or is tiny, so the flags do not depend on when
  tininess is detected; `:rna` and mode codes above 4 always take the
  reference.

The mode as a value is read once, at run time, by the helper. Everything else
(`:rna`, f16/bf16, the other `fflags`, `frem`, `fcvt-to-int`, ...) lowers
from the reference. No `fesetround` is
used: the reference is exact and keeps the generated code free of global float
state.

## Exact cases for instruction selection

`src/isel/fexact.lisp` holds the float identities a cover may use where IEEE
754 says a rounding cannot happen (docs/meta.md, "Floats: derivation": an
exact case is proved by the IEEE argument written with it, and checked on
samples). `double-facts` reads a binary64 bit pattern built of a sign, an
exponent and a fraction (the SPU's `spu-wide`, a macro for that) as its
trailing zero fraction bits and its exponent range:

* `fexact-product`: a product whose significands fit 53 bits together and
  whose exponents keep it normal and finite is exact, so `(fmul :f64 rm a b)`
  is `(fmul :f64 :rne a b)` in every mode (two widened singles: 24 bits each,
  exponents 896 to 1151);
* `fexact-sum`: away from overflow, `(fadd :f64 rm a b)` in `:rtz` or `:rup`
  is the nearest-even sum moved one unit toward the exact sum by the sign of
  TwoSum's error (P2's `fdir` rule as an expression of the core primitives,
  all in `:rne`); `:rdn` is left out for the -0 of x + -x.
* a fused multiply-add whose product is exact (`fexact-product`) is the sum
  of that product, rounded once: `(ffma :f64 rm a b c)` is
  `(fadd :f64 rm (fmul :f64 :rne a b) c)`;
* a difference is the sum of the negated subtrahend (IEEE 754 defines it so):
  `(fsub :f64 rm a b)` is `(fadd :f64 rm a (fneg :f64 b))`;
* the sign-bit spellings (`fbits-alternatives`): `fsign` is bit 63, `fzero-p`
  is the 63 magnitude bits all zero, and `flt` of two patterns not negative
  and finite (a `(wrap 63 d)` of a `d` whose facts show it finite, or such a
  constant) is the order of the integers they are.

One rule is of another kind: it spells what reads an operation, not the
operation.

* a reader of single precision (`fexact-single-read`): the quotient of two
  24-bit values rounded toward zero and the one rounded to nearest even
  differ as doubles (in the last bit, for half the operands), but a bit field
  from bit 29 up, the sign, a zero test and an order against a 24-bit value
  read them alike, of the quotient, its magnitude or its negation. With
  integer significands A and B below 2^24, a/b is a 24-bit value m/2^23 or
  more than 2^-47 from it (`|A' - m B| / (2^23 B)`, an integer over less
  than 2^47), and a rounding to 53 bits moves it by less than 2^-52: both
  roundings stay on the same side of every 24-bit value. The quotient must
  be normal and finite by its operands' exponents; a zero operand gives the
  same zero, infinity or NaN in every mode. The SPU's frest is such a
  quotient (1 over a widened single) read by its narrowing only, so its
  plan divides once, to nearest even, with no step toward zero. The bits
  agree down to bit 23 by the same count; the rule asks for no more than a
  single holds.

The facts carry through a sign operation (`fneg`, `fabs`: the same
magnitude) and an exact product (significands of 53-za and 53-zb bits make
one of at most 106-za-zb, so za+zb-53 trailing zeros; the biased exponent is
ea+eb-1023, one more with a carry), so a widened single's product is known
finite and its narrowing's comparisons read as integer ones.

`isel_fexact` checks each on sampled operands in every mode against the
reference primitives, and that each condition is needed (the same rules on
plain doubles, or with the step the other way, differ), and the product's
facts against the products themselves. For the reader's rule it shows each
reader on 1/x and x/y, the conditions (an order against a 53-bit value,
operands of 53 bits, a quotient past the largest finite value: each a
difference when spelled by hand), and its bound: the rule moved to bit 22
is caught by one pair of singles, built so that the quotient lies less than
half a unit under a 30-bit value.

## Tests

* `core_float` (`tests/core/float.lisp`): each primitive on values IEEE
  754-2019 fixes, including what the host cannot check (ties away, tininess
  before rounding, binary16 and bfloat16, minimum/maximum, minNum/maxNum,
  saturating conversions, flush to zero).
* `core_fltdiff` and `lower_fltdiff`: `tests/core/fltdiff.c`, compiled with
  strict IEEE semantics (`-ffp-model=strict`, or GCC's `-frounding-math
  -fsignaling-nans`), writes random f32/f64 cases (zeros, infinities, quiet
  and signaling NaNs, subnormals, near overflow and underflow, exact ties)
  for every rounding mode the host has (`fesetround`), with the host's
  result and flags (tininess after rounding, as x86 detects it);
  `tests/core/fltdiff.lisp` checks each primitive and its `fflags`,
  evaluated (the reference) and lowered (native C in round to nearest even,
  the `fdir` helpers for `fadd` `fsub` `fmul` `ffma` `fdiv` `fsqrt` in the
  other modes, the reference for the rest).
* `lower_fltdir` (`tests/core/fltdir.lisp`): the `fdir` helpers against the
  reference functions, called in the same lowered program, on operands drawn
  where the helpers' choices change (subnormals, around 2^(emin + p), near
  overflow, cancellations, alignments and ties; for the conversion to single
  a single's value, a tie between two singles and the doubles next to it,
  around the smallest and the largest singles), every mode as a constant and
  as a value, results and flags with both tininess rules.

* `core_extdiff` and `lower_extdiff`: `tests/core/extdiff.c`, built with
  GNU MPFR [MPFR] where it is installed, writes random `:ext68k` cases
  (denormals, exponent 0 with the integer bit 1, unnormals, near overflow
  and underflow, cancellations) in four modes and four rounding
  precisions: add, sub, mul, div, sqrt, rem, round to integer, the
  conversions from and to f64/f32 and integers, the comparison. MPFR rounds
  each once to the precision in the format's exponent range
  (`mpfr_check_range`, `mpfr_subnormalize`); tininess is after rounding.
  `tests/core/extdiff.lisp` checks results and `fflags`, evaluated and
  lowered.

## The ISAs

* **x86** (`src/isa/x86/fp.lisp`, generated bodies in `src/isa/x86/gen`):
  SSE/AVX/FMA arithmetic, square roots, minimum/maximum, the fused
  multiply-adds, the conversions (with x86's "integer indefinite" around
  `fcvt-to-int`), the comparisons (CMPPS's 32 predicates, (U)COMISD) and
  ROUNDSD are the primitives under MXCSR's rules written out (rounding
  control, DAZ, FTZ, x86's NaN choice and QNaN indefinite, the exception
  flags and #XM); `x86_fpdiff` checks 91 forms against the building
  machine's CPU on random operands and random MXCSR settings (results and
  MXCSR equal).

## Changes to the shared contract

The contract the agents converting the ISAs started from
(`ieee-spec.md`, 2026-12-01) is kept, with these changes:

* `fcvt-to-int` takes the saturation bounds: `(fcvt-to-int fmt rm a lo hi)`
  instead of returning an unbounded integer or the keywords `:nan` / `:inf`
  (keywords and unbounded integers have no runtime representation in the
  static subset, docs/lisp.md). A NaN gives 0. An ISA with another rule
  tests `fnan-p` and the range itself: x86's "integer indefinite" is
  `(fcvt-to-int f rm a (- min 1) (+ max 1))` and a test of the bounds, or
  `fflags`' invalid bit with the true bounds.
* `fflags` takes the primitive's own argument list after `op` (so `frem`,
  the comparisons and the minimum/maximum, which have no `rm`, have none
  there), and its tininess option is spelled `:tiny :before` / `:tiny
  :after` (default after).
* Added: `fminnum`, `fmaxnum` as names of their own (the contract named
  them in the `fmin` row), `:bf16`, the flag constants, `*float-formats*`,
  `*rounding-modes*`.
* The classification predicates (`-p`) return `t`/`nil`; `fsign` and the
  comparisons return 0/1.
