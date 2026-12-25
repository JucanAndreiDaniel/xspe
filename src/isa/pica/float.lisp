;;;; float.lisp - the PICA200's float formats (float24, float16, float20, float31) and its multiply rule.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PICA's own floats are a sign, an exponent of E bits (bias 2^(E-1) - 1)
;;;; and a mantissa of M bits, without NaN boxing: float24 (M 16, E 7) for
;;;; the shader uniforms, the vertex attributes of immediate mode and the
;;;; default attributes; float16 (M 10, E 5) and float20 (M 12, E 7) in the
;;;; lighting registers; float31 (M 23, E 7) in the viewport registers
;;;; [3DBREW] *(unverified)*. Their conversion to f32 is Azahar's
;;;; Float<M, E>::FromRaw, as ScarletNX ports it (pica.c, snx_ctr_pica_float)
;;;; [SCARLETNX] [AZAHAR]:
;;;;   - a zero exponent and mantissa is a zero of the sign;
;;;;   - a zero exponent and a mantissa is a denormal, renormalised without
;;;;     loss (the hardware flushes it, Azahar's comment says; this keeps
;;;;     Azahar's value);
;;;;   - an all-ones exponent is an infinity or a NaN (the mantissa moved up);
;;;;   - else the exponent rebiased to f32's.
;;;;
;;;; The multiply rule: a product that is a NaN although neither factor is
;;;; one (zero times infinity) is +0 [SCARLETNX] (pica.c snx_ctr_pica_mul,
;;;; Azahar's "PICA multiplication") *(unverified on hardware)*. MUL, DP3,
;;;; DP4, DPH, DPHI, MAD and MADI multiply with it.

(in-package :isa.pica)

(defun pica-float->f32 (raw m e)
  "the PICA float RAW (a sign, an exponent of E bits, a mantissa of M bits) as f32 bits"
  (declare (type u32 raw) (type (unsigned-byte 5) m e))
  (let* ((bias (- 127 (- (ash 1 (- e 1)) 1)))
         (exponent (ldb (byte e m) raw))
         (mantissa (ldb (byte m 0) raw))
         (sign (ash (ldb (byte 1 (+ e m)) raw) 31)))
    (declare (type (signed-byte 32) bias exponent) (type u32 mantissa sign))
    (cond ((and (= exponent 0) (= mantissa 0)) sign)
          ((= exponent 0)
           (let ((x (+ bias 1)))
             (declare (type (signed-byte 32) x))
             (dotimes (k 24)
               (when (= (ldb (byte 1 m) mantissa) 0)
                 (setq x (- x 1) mantissa (wrap 32 (ash mantissa 1)))))
             (logior sign (ash (ldb (byte 8 0) x) 23) (ash (ldb (byte m 0) mantissa) (- 23 m)))))
          ((= exponent (- (ash 1 e) 1))
           (logior sign (ash #xFF 23) (ash mantissa (- 23 m))))
          (t (logior sign (ash (ldb (byte 8 0) (+ bias exponent)) 23) (ash mantissa (- 23 m)))))))

(defun pica-f24->f32 (raw) "float24 RAW as f32 bits" (declare (type u32 raw)) (pica-float->f32 raw 16 7))
(defun pica-f16->f32 (raw) "float16 RAW as f32 bits" (declare (type u32 raw)) (pica-float->f32 raw 10 5))
(defun pica-f20->f32 (raw) "float20 RAW as f32 bits" (declare (type u32 raw)) (pica-float->f32 raw 12 7))
(defun pica-f31->f32 (raw) "float31 RAW as f32 bits" (declare (type u32 raw)) (pica-float->f32 raw 23 7))

(defun pica-f32->f24 (f)
  "the f32 F as float24, the mantissa truncated, an exponent out of range a zero or an infinity of the sign
   (for tests and harnesses: an exact value round-trips)"
  (declare (type u32 f))
  (let* ((sign (ash (ldb (byte 1 31) f) 23)) (e (ldb (byte 8 23) f)) (mant (ldb (byte 16 7) f))
         (x (- e 64)))
    (declare (type (signed-byte 32) x))
    (cond ((= e 0) sign)
          ((= e 255) (logior sign (ash #x7F 16) mant))
          ((<= x 0) sign)
          ((>= x 127) (logior sign (ash #x7F 16)))
          (t (logior sign (ash x 16) mant)))))

(deflane pica-mul-lane (a b)
  "A * B as the PICA multiplies: a NaN product of two numbers (zero times infinity) is +0"
  (if (= (funord :f32 (fmul :f32 :rne a b) 0) 1)
      (if (= (funord :f32 a b) 1) (fmul :f32 :rne a b) 0)
      (fmul :f32 :rne a b)))

(defmacro pica-mul (a b) `(pica-mul-lane ,a ,b))

(deflane pica-to-s32 (f)
  "the f32 F as a signed integer, rounded toward zero, as x86 converts it: a NaN or a value out of range is
   #x80000000 (ScarletNX's to_s32, MOVA's conversion) [SCARLETNX]"
  (if (= (logand (fle :f32 (fconst :f32 -2147483648.0) f) (flt :f32 f (fconst :f32 2147483648.0))) 1)
      (wrap 32 (fcvt-to-int :f32 :rtz f -2147483648 2147483647))
      #x80000000))
