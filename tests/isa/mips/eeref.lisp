;;;; eeref.lisp - the EE's single precision against an integer reference (mips_eefloat).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; src/isa/mips/eefloat.lisp writes the EE's arithmetic as rules around the
;;;; IEEE primitives. Before that it was this integer implementation (each
;;;; operand unpacked to sign, mantissa and exponent, combined exactly,
;;;; truncated by REF-FPACK), kept here as the reference: both must agree on
;;;; every operand, flags included. [EEUM] ch. 8, [VUUM].

(in-package :isa.mips)

(defun ref-fpack (sign m e)
  "the single SIGN * M * 2^E (M >= 0 an integer) truncated to 24 bits, with
   overflow to +-MAX (EF-O) and underflow to a zero of its sign (EF-U); the
   flags at bit 32"
  (declare (type (unsigned-byte 1) sign) (type (unsigned-byte 128) m) (type (signed-byte 32) e))
  (if (= m 0)
      (ash sign 31)
      (let* ((sh (- (integer-length m) 24))
             (mm (ash m (- sh)))
             (be (+ e sh 150)))
        (cond ((> be 255) (logior (ash sign 31) +ee-max+ (ash +ef-o+ 32)))
              ((< be 1) (logior (ash sign 31) (ash +ef-u+ 32)))
              (t (logior (ash sign 31) (ash be 23) (bit-field mm 0 23)))))))

(defun ref-fadd (a b)
  "A + B"
  (declare (type (unsigned-byte 32) a b))
  (let ((ma (ef-mant a)) (mb (ef-mant b)) (sa (ef-sign a)) (sb (ef-sign b))
        (ea (ef-bexp a)) (eb (ef-bexp b)))
    (cond
      ((and (= ma 0) (= mb 0)) (ash (logand sa sb) 31)) ; -0 + -0 = -0, else +0
      ((= mb 0) a)
      ((= ma 0) b)
      (t
       ;; the larger magnitude first
       (when (or (< ea eb) (and (= ea eb) (< ma mb)))
         (psetq ma mb mb ma sa sb sb sa ea eb eb ea))
       ;; 27 guard bits; the smaller operand's bits below them kept as a
       ;; sticky bit, which with an even ma*2^27 truncates exactly
       (let* ((d (- ea eb))
              (big (ash ma 27))
              (small (cond ((<= d 27) (ash mb (- 27 d)))
                           ((>= d 52) 1)
                           (t (logior (ash mb (- 27 d))
                                      (if (= (logand mb (1- (ash 1 (- d 27)))) 0) 0 1)))))
              (m (if (= sa sb) (+ big small) (- big small))))
         (if (= m 0)
             0
             (ref-fpack sa m (- ea 177))))))))

(defun ref-fneg (a)
  (declare (type (unsigned-byte 32) a))
  (logxor a #x80000000))

(defun ref-fsub (a b)
  "A - B"
  (declare (type (unsigned-byte 32) a b))
  (ref-fadd a (ref-fneg b)))

(defun ref-fmul (a b)
  "A * B"
  (declare (type (unsigned-byte 32) a b))
  (let ((ma (ef-mant a)) (mb (ef-mant b)) (s (logxor (ef-sign a) (ef-sign b))))
    (if (or (= ma 0) (= mb 0))
        (ash s 31)
        (ref-fpack s (* ma mb) (- (+ (ef-bexp a) (ef-bexp b)) 300)))))

(defun ref-fdiv (a b)
  "A / B; by zero +-MAX with EF-D, or EF-I for 0 / 0"
  (declare (type (unsigned-byte 32) a b))
  (let ((ma (ef-mant a)) (mb (ef-mant b)) (s (logxor (ef-sign a) (ef-sign b))))
    (cond ((= mb 0) (logior (ash s 31) +ee-max+ (ash (if (= ma 0) +ef-i+ +ef-d+) 32)))
          ((= ma 0) (ash s 31))
          (t (ref-fpack s (truncate (ash ma 26) mb) (- (ef-bexp a) (ef-bexp b) 26))))))

(defun ref-fsqrt (b)
  "the square root of B; of the magnitude with EF-I when B is negative; a
   zero is kept with its sign"
  (declare (type (unsigned-byte 32) b))
  (let ((mb (ef-mant b)) (e (- (ef-bexp b) 150)))
    (if (= mb 0)
        (ash (ef-sign b) 31)
        (let ((m (if (oddp e) (ash mb 1) mb)) (e2 (if (oddp e) (- e 1) e)))
          ;; sqrt(m * 2^e2) = isqrt(m * 2^26) * 2^(e2/2 - 13)
          (logior (ref-fpack 0 (isqrt (ash m 26)) (- (ash e2 -1) 13))
                  (if (= (ef-sign b) 1) (ash +ef-i+ 32) 0))))))

(defun ref-frsqrt (a b)
  "A / sqrt(B), truncated once; B zero: +-MAX (B's sign) with EF-D; B
   negative: of its magnitude with EF-I (as PCSX2's RSQRT_S)"
  (declare (type (unsigned-byte 32) a b))
  (let ((ma (ef-mant a)) (mb (ef-mant b)) (flag (if (= (ef-sign b) 1) (ash +ef-i+ 32) 0)))
    (cond ((= mb 0) (logior (ash (ef-sign b) 31) +ee-max+ (ash +ef-d+ 32)))
          ((= ma 0) (logior (ash (ef-sign a) 31) flag))
          (t
           (let* ((eb (- (ef-bexp b) 150))
                  (m (if (oddp eb) (ash mb 1) mb)) (eb2 (if (oddp eb) (- eb 1) eb)))
             ;; a / sqrt(m 2^eb2) = sqrt(ma^2 2^28 / m) * 2^(ea - eb2/2 - 14),
             ;; and isqrt(floor(x)) = floor(sqrt(x))
             (logior (ref-fpack (ef-sign a) (isqrt (truncate (ash (* ma ma) 28) m))
                               (- (ef-bexp a) 150 (ash eb2 -1) 14))
                     flag))))))

(defun ref-fcvt-sw (x)
  "the 32-bit signed integer X as a single, truncated"
  (declare (type (unsigned-byte 32) x))
  (let ((v (sext 32 x)))
    (ref-fpack (if (< v 0) 1 0) (abs v) 0)))

(defun ref-fcvt-ws (x)
  "single X as a 32-bit signed integer, truncated toward zero; beyond the
   range #x7FFFFFFF or #x80000000 by its sign"
  (declare (type (unsigned-byte 32) x))
  (let ((m (ef-mant x)) (be (ef-bexp x)))
    (cond ((= m 0) 0)
          ((> be 157) (if (= (ef-sign x) 1) #x80000000 #x7FFFFFFF))
          (t (let ((v (ash m (- be 150))))
               (wrap 32 (if (= (ef-sign x) 1) (- v) v)))))))


(defun ref-fkey (x)
  (cond ((= (ef-bexp x) 0) 0)
        ((= (ef-sign x) 1) (- (bit-field x 0 31)))
        (t (bit-field x 0 31))))

(defun ref-ftoi (x n)
  (let ((m (ef-mant x)) (be (+ (ef-bexp x) n)))
    (cond ((= m 0) 0)
          ((> be 157) (if (= (ef-sign x) 1) #x80000000 #x7FFFFFFF))
          (t (let ((v (ash m (- be 150)))) (wrap 32 (if (= (ef-sign x) 1) (- v) v)))))))

(defun ref-itof (x n)
  (let ((v (sext 32 x)))
    (wrap 32 (ref-fpack (if (< v 0) 1 0) (abs v) (- n)))))

;;; ---- the comparison

(defvar *seed* 12345)
(defun rnd (bits)
  "a deterministic pseudo-random integer of BITS bits"
  (let ((v 0))
    (dotimes (i (ceiling bits 16) (ldb (byte bits 0) v))
      (setq *seed* (mod (+ (* *seed* 1103515245) 12345) 2147483648))
      (setq v (logior (ash v 16) (ldb (byte 16 8) *seed*))))))

(defun sample ()
  "an EE single: an exponent near the others' half the time (sums that
   cancel, truncations), the extremes (0, 1, 254, 255) often"
  (let ((e (case (rnd 3) (0 0) (1 255) (2 (+ 1 (rnd 1))) (3 (- 254 (rnd 1))) (t (+ 120 (rnd 4))))))
    (logior (ash (rnd 1) 31) (ash e 23) (if (= (rnd 2) 0) (ash (rnd 4) 19) (rnd 23)))))

(defvar *bad* 0)
(defmacro same (name n new old)
  `(let ((bad 0))
     (dotimes (i ,n)
       (let ((a (sample)) (b (sample)))
         (declare (ignorable a b))
         (unless (= ,new ,old)
           (when (< bad 3) (format t "~A ~8,'0X ~8,'0X: ~X, the reference ~X~%" ,name a b ,new ,old))
           (setq bad (+ bad 1)))))
     (format t "~A: ~D samples~:[, ~D wrong~;~]~%" ,name ,n (= bad 0) bad)
     (setq *bad* (+ *bad* bad))))

(same "add" 6000 (ee-fadd a b) (ref-fadd a b))
(same "sub" 6000 (ee-fsub a b) (ref-fsub a b))
(same "mul" 6000 (ee-fmul a b) (ref-fmul a b))
(same "div" 6000 (ee-fdiv a b) (ref-fdiv a b))
(same "sqrt" 6000 (ee-fsqrt b) (ref-fsqrt b))
(same "rsqrt" 6000 (ee-frsqrt a b) (ref-frsqrt a b))
(same "cvt.s.w" 6000 (ee-fcvt-sw (logxor a (ash b -3))) (ref-fcvt-sw (logxor a (ash b -3))))
(same "cvt.w.s" 6000 (ee-fcvt-ws a) (ref-fcvt-ws a))
(same "eq" 6000 (ee-feq a b) (b2i (= (ref-fkey a) (ref-fkey b))))
(same "lt" 6000 (ee-flt a b) (b2i (< (ref-fkey a) (ref-fkey b))))
(same "le" 6000 (ee-fle a b) (b2i (<= (ref-fkey a) (ref-fkey b))))
(same "lt, equal magnitudes" 2000 (ee-flt a (logxor a (logand b #x80000000)))
      (b2i (< (ref-fkey a) (ref-fkey (logxor a (logand b #x80000000))))))
(dolist (n '(0 4 12 15))
  (same (format nil "ftoi~D" n) 5000 (ee-ftoi a n) (ref-ftoi a n))
  (same (format nil "itof~D" n) 5000 (ee-itof (logxor a (ash b -5)) n) (ref-itof (logxor a (ash b -5)) n)))
(format t "~:[~D DIFFERENCES~;eefloat.lisp agrees with the integer reference~]~%" (= *bad* 0) *bad*)
