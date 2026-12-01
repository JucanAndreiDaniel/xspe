/* fltdiff.c - the IEEE primitives' cases from the host's C floats.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Writes, as Lisp (fltcases.lisp, loaded before fltdiff.lisp), random
 * operations on f32 and f64 bit patterns (zeros, infinities, quiet and
 * signaling NaNs, subnormals, values near overflow and underflow, exact
 * ties) in each rounding mode the host has (fesetround: to nearest even,
 * toward zero, up, down), with the result and the exception flags the host
 * gives: the reference the primitives of src/core/float.lisp are tested
 * against (tests core_fltdiff and lower_fltdiff).
 *
 * A case is 8 words: op, width (32 or 64), rounding mode (the kit's code),
 * a, b, c, result, flags (the kit's mask; 255: not checked). A NaN result
 * is written as the kit's default NaN: the primitives promise a NaN, the
 * host's payload is its own. Compiled for strict IEEE semantics (rounding
 * mode and exceptions observed, no contraction; tests/core/fltcases.cmake).
 *
 * usage: fltdiff CASES-PER-OP-AND-MODE SEED
 */
#include <fenv.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#pragma STDC FENV_ACCESS ON

enum { ADD, SUB, MUL, DIV, SQRT, FMA, CVT, I2F, F2I, RINT, REM, EQ, LT, LE, UNORD, NOPS };
static const char *const names[NOPS] = {"add", "sub", "mul", "div", "sqrt", "fma", "cvt", "i2f",
					"f2i", "rint", "rem", "eq", "lt", "le", "unord"};
/* the kit's codes: 0 nearest even, 1 nearest away (no C mode), 2 toward zero, 3 up, 4 down */
static const int modes[5] = {FE_TONEAREST, -1, FE_TOWARDZERO, FE_UPWARD, FE_DOWNWARD};

static uint64_t state;
static uint64_t rnd(void)
{
	state ^= state << 13;
	state ^= state >> 7;
	state ^= state << 17;
	return state;
}

static uint64_t mask(int n) { return n >= 64 ? ~(uint64_t)0 : ((uint64_t)1 << n) - 1; }

/* a random bit pattern of the format, from one of the interesting classes */
static uint64_t gen(int w)
{
	int we = w == 32 ? 8 : 11, wm = w == 32 ? 23 : 52;
	uint64_t emax = mask(we), bias = mask(we - 1), sign = rnd() & 1, frac = rnd() & mask(wm), e;
	switch (rnd() % 12) {
	case 0: e = 0, frac = 0; break;                                  /* zero */
	case 1: e = emax, frac = 0; break;                               /* infinity */
	case 2: e = emax, frac |= (uint64_t)1 << (wm - 1); break;        /* quiet NaN */
	case 3: e = emax, frac = (frac & mask(wm - 1)) | 1; break;       /* signaling NaN */
	case 4: e = 0, frac |= frac == 0; break;                         /* subnormal */
	case 5: e = 1 + rnd() % (wm + 2); break;                         /* near underflow */
	case 6: e = emax - 1 - rnd() % 3; break;                         /* near overflow */
	case 7: e = bias - 2 + rnd() % 5; break;                         /* near 1 */
	case 8:                                                          /* integers and halves */
		e = bias + rnd() % (wm + 2);
		if (wm - (int)(e - bias) > 1)
			frac &= ~mask(wm - (int)(e - bias) - 1);
		break;
	default: e = 1 + rnd() % (emax - 1); break;
	}
	return sign << (we + wm) | e << wm | frac;
}

static float f32(uint64_t u)
{
	uint32_t v = (uint32_t)u;
	float f;
	memcpy(&f, &v, 4);
	return f;
}
static double f64(uint64_t u)
{
	double d;
	memcpy(&d, &u, 8);
	return d;
}
static uint64_t b32(float f)
{
	uint32_t v;
	if (f != f)
		return 0x7FC00000;
	memcpy(&v, &f, 4);
	return v;
}
static uint64_t b64(double d)
{
	uint64_t v;
	if (d != d)
		return UINT64_C(0x7FF8000000000000);
	memcpy(&v, &d, 8);
	return v;
}

static unsigned flags(void)
{
	int e = fetestexcept(FE_ALL_EXCEPT);
	return (e & FE_INVALID ? 1u : 0) | (e & FE_DIVBYZERO ? 2u : 0) | (e & FE_OVERFLOW ? 4u : 0) |
	       (e & FE_UNDERFLOW ? 8u : 0) | (e & FE_INEXACT ? 16u : 0);
}

static volatile float fa, fb, fc, fr;
static volatile double da, db, dc, dr;
static volatile long long ir;

/* one case: the operands, then the host's result and flags */
static void one(int op, int w, int rm, int c)
{
	uint64_t a = gen(w), b = gen(w), cc = gen(w), r = 0;
	unsigned fl;
	int we = w == 32 ? 8 : 11, wm = w == 32 ? 23 : 52;
	if (op == CVT && w == 64)
		a = gen(32);                        /* to f64 from f32 */
	if (op == CVT && w == 32 && rnd() % 3 == 0) /* an f64 with an exact f32 tie */
		a = (gen(64) & ~mask(29)) | ((uint64_t)1 << 28);
	if (op == I2F)
		a = rnd() >> (rnd() % 64), a = rnd() & 1 ? (uint64_t)-(int64_t)a : a;
	if ((op == ADD || op == SUB) && rnd() % 4 == 0) { /* b: half an ulp of a, an exact tie */
		uint64_t ea = (a >> wm) & mask(we);
		if (ea > (uint64_t)wm + 1 && ea < mask(we))
			b = (rnd() & 1) << (we + wm) | (ea - wm - 1) << wm;
	}
	if ((op == EQ || op == LE) && rnd() % 3 == 0)
		b = rnd() & 1 ? a : a ^ ((uint64_t)1 << (we + wm)); /* equal values, or opposite zeros */
	fesetround(modes[rm]);
	feclearexcept(FE_ALL_EXCEPT);
	if (w == 32) {
		fa = f32(a), fb = f32(b), fc = f32(cc);
		switch (op) {
		case ADD: fr = fa + fb; r = b32(fr); break;
		case SUB: fr = fa - fb; r = b32(fr); break;
		case MUL: fr = fa * fb; r = b32(fr); break;
		case DIV: fr = fa / fb; r = b32(fr); break;
		case SQRT: fr = sqrtf(fa); r = b32(fr); break;
		case FMA: fr = fmaf(fa, fb, fc); r = b32(fr); break;
		case CVT: da = f64(a); fr = (float)da; r = b32(fr); break;
		case I2F: fr = (float)(int64_t)a; r = b32(fr); break;
		case RINT: fr = rintf(fa); r = b32(fr); break;
		case REM: fr = remainderf(fa, fb); r = b32(fr); break;
		}
	} else {
		da = f64(a), db = f64(b), dc = f64(cc);
		switch (op) {
		case ADD: dr = da + db; r = b64(dr); break;
		case SUB: dr = da - db; r = b64(dr); break;
		case MUL: dr = da * db; r = b64(dr); break;
		case DIV: dr = da / db; r = b64(dr); break;
		case SQRT: dr = sqrt(da); r = b64(dr); break;
		case FMA: dr = fma(da, db, dc); r = b64(dr); break;
		case CVT: fa = f32(a); dr = (double)fa; r = b64(dr); break;
		case I2F: dr = (double)(int64_t)a; r = b64(dr); break;
		case RINT: dr = rint(da); r = b64(dr); break;
		case REM: dr = remainder(da, db); r = b64(dr); break;
		}
	}
	if (op == F2I) {
		/* the integer of a rounded in the mode, saturated to the signed
		 * 64-bit range, 0 for a NaN; the flags of the host's conversion */
		double x, y;
		ir = w == 32 ? llrintf(f32(a)) : llrint(f64(a));
		fl = flags();
		x = w == 32 ? (double)f32(a) : f64(a);
		y = nearbyint(x);
		r = x != x ? 0 : y >= 0x1p63 ? (uint64_t)INT64_MAX : y < -0x1p63 ? (uint64_t)INT64_MIN : (uint64_t)(int64_t)y;
	} else if (op >= EQ) {
		if (w == 32) {
			fa = f32(a), fb = f32(b);
			r = op == EQ ? fa == fb : op == LT ? isless(fa, fb) : op == LE ? islessequal(fa, fb) : isunordered(fa, fb);
		} else {
			da = f64(a), db = f64(b);
			r = op == EQ ? da == db : op == LT ? isless(da, db) : op == LE ? islessequal(da, db) : isunordered(da, db);
		}
		fl = flags();
	} else
		fl = op == REM ? 255 : flags();
	fesetround(FE_TONEAREST);
	printf("(flt-case %d '(%d %d %d %llu %llu %llu %llu %u))\n", c, op, w, rm, (unsigned long long)a,
	       (unsigned long long)b, (unsigned long long)cc, (unsigned long long)r, fl);
}

int main(int argc, char **argv)
{
	int n = argc > 1 ? atoi(argv[1]) : 20, op, w, rm, i, c = 0, total = 0;
	state = argc > 2 ? strtoull(argv[2], NULL, 0) * 0x9E3779B97F4A7C15ull | 1 : 1;
	for (op = 0; op < NOPS; op++)
		total += 2 * n * (op >= REM ? 1 : 4);
	printf(";; generated by tests/core/fltdiff.c (%d cases, seed %s): see there\n", total, argc > 2 ? argv[2] : "1");
	printf("(in-package :core)\n");
	printf("(defconstant +flt-ncases+ %d)\n", total);
	printf("(defparameter *flt-cases* (make-array %d :element-type '(unsigned-byte 64) :initial-element 0))\n",
	       total * 8);
	printf("(declaim (type (simple-array (unsigned-byte 64) (%d)) *flt-cases*))\n", total * 8);
	printf("(defun flt-case (c words)\n"
	       "  (let ((i (* c 8)))\n"
	       "    (dolist (w words) (setf (aref *flt-cases* i) w) (setq i (+ i 1)))))\n");
	printf(";; the operations: %s", names[0]);
	for (op = 1; op < NOPS; op++)
		printf(" %s", names[op]);
	printf("\n");
	for (op = 0; op < NOPS; op++)
		for (w = 32; w <= 64; w += 32)
			for (rm = 0; rm < 5; rm++) {
				if (rm == 1 || (op >= REM && rm != 0))
					continue;
				for (i = 0; i < n; i++)
					one(op, w, rm, c++);
			}
	return 0;
}
