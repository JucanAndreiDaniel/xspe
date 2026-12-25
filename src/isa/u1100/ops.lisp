;;;; ops.lisp - the UNIVAC 1100's arithmetic and operands: the one's complement adder, the address, the j field.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The adder is subtractive ([U1107] 2-6, [U1108-R1] 4-1 to 4-5): a + b is
;;;; a - not b, with an end-around borrow. So only (-0) + (-0) and (-0) -
;;;; (+0) give -0, and x + (-x) gives +0 ([U1108-R1] 4-5). The carry D0 is
;;;; the end-around carry of a + b, 1 when a + b (unsigned) is 2^36 or more;
;;;; this gives each row of Table 4-2. The overflow D1: two operands of one
;;;; sign and a result of the other (Table 4-1).
;;;;
;;;; The address U ([U1108-R1] 6): u + Xm(x) by an 18-bit one's complement
;;;; adder; with h = 1 and x not 0, Xm + Xi to Xm; with i = 1, bits 21 to 0
;;;; of the word at U (main storage) take the place of the instruction's,
;;;; and the address is made again. The chain has no bound, as on the
;;;; machine: there, an I/O interrupt ends one in guard mode only.
;;;;
;;;; The j field ([U1108-R1] Fig. 5-1 and 5-2, [U1107] Figs. 3-7 and 3-8):
;;;;   0 W, 1 H2, 2 H1, 3 XH2, 4 XH1 (QW: Q2), 5 T3 (Q4), 6 T2 (Q3),
;;;;   7 T1 (Q1), 010 to 015 S6 to S1, 016 U, 017 XU.
;;;; X fills with the sign; Q and S with zeros. A store changes only the
;;;; field. A control register is read and written as a whole word.

(in-package :isa.u1100)

;;; ---- one's complement --------------------------------------------------------------------

(defun oc-add (x y w)
  "x + y in W bits (36 or 18), by the subtractive adder"
  (declare (type (unsigned-byte 64) x y) (type (unsigned-byte 8) w))
  (let* ((m (- (ash 1 w) 1)) (c (logxor y m)))
    (declare (type (unsigned-byte 64) m c))
    (the (unsigned-byte 64) (if (>= x c) (- x c) (+ x (- m c))))))

(defun oc-neg (x w)
  (declare (type (unsigned-byte 64) x) (type (unsigned-byte 8) w))
  (the (unsigned-byte 64) (logxor x (- (ash 1 w) 1))))

(defun oc-neg-p (x w)
  (declare (type (unsigned-byte 64) x) (type (unsigned-byte 8) w))
  (= (bit-at x (- w 1)) 1))

(defun oc-mag (x w)
  "|x| in W bits"
  (declare (type (unsigned-byte 64) x) (type (unsigned-byte 8) w))
  (the (unsigned-byte 64) (if (oc-neg-p x w) (oc-neg x w) x)))

(defun oc-sext (x from)
  "X of FROM bits to 36, its sign filled"
  (declare (type (unsigned-byte 64) x) (type (unsigned-byte 8) from))
  (the (unsigned-byte 64)
       (if (= (bit-at x (- from 1)) 1) (logior x (logxor +m36+ (- (ash 1 from) 1))) x)))

(defun oc-key (x)
  "X's order as a signed number with +0 above -0 ([U1108-R1] 4-5): the sign bit inverted"
  (declare (type (unsigned-byte 64) x))
  (the (unsigned-byte 64) (logxor x #x800000000)))

(defun u11-add (cpu x y)
  "x + y (36 bits), with the carry and the overflow to the designators"
  (declare (type u1100 cpu) (type (unsigned-byte 64) x y))
  (let ((r (oc-add x y 36)))
    (declare (type (unsigned-byte 64) r))
    (with-u1100
      (set-reg psr (logior (logand (reg psr) (lognot 3))
                           (if (> (+ x y) +m36+) +d-carry+ 0)
                           (if (and (eq (oc-neg-p x 36) (oc-neg-p y 36)) (not (eq (oc-neg-p r 36) (oc-neg-p x 36))))
                               +d-overflow+ 0))))
    r))

;;; ---- the address and the operand ---------------------------------------------------------

(defun u11-ea (cpu insn abits)
  "the address U of INSN, the increments and the indirect chain done"
  (declare (type u1100 cpu) (type (unsigned-byte 64) insn) (type (unsigned-byte 8) abits))
  (let ((w insn) (u 0))
    (declare (type (unsigned-byte 64) w) (type (unsigned-byte 64) u))
    (loop
      (let ((x (bit-field w 18 4)) (h (bit-at w 17)) (i (bit-at w 16)))
        (setq u (bit-field w 0 16))
        (unless (= x 0)
          (let* ((xr (u1100-x cpu x)) (xv (aref (u1100-cr cpu) xr)))
            (declare (type (unsigned-byte 64) xv))
            (setq u (oc-add u (bit-field xv 0 18) 18))
            (when (= h 1)
              (setf (aref (u1100-cr cpu) xr)
                    (dpb (oc-add (bit-field xv 0 18) (bit-field xv 18 18) 18) (byte 18 0) xv)))))
        (if (= i 1)
            (if (= (u1100-sys-mode cpu) 0)
                (setq w (u1100-word cpu u))
                (let ((pa (u1100-translate cpu u 1 abits)))
                  (declare (type (unsigned-byte 32) pa))
                  (if (/= (u1100-exc cpu) 0)
                      (return 0)
                      (setq w (u1100-word cpu pa)))))
            (return u))))))

(defun u11-read (cpu u abits)
  "the word at U: a control register below 0200, else main storage (translated via SLR/BDT in system mode)"
  (declare (type u1100 cpu) (type (unsigned-byte 64) u) (type (unsigned-byte 8) abits))
  (the (unsigned-byte 64)
       (if (< u #o200)
           (if (and (/= (u1100-guard-p cpu) 0) (>= u #o100))
               (progn (with-u1100 (raise :guard :address u)) 0)
               (aref (u1100-cr cpu) u))
           (let ((pa (u1100-translate cpu u 1 abits)))
             (declare (type (unsigned-byte 32) pa))
             (if (/= (u1100-exc cpu) 0) 0 (u1100-word cpu pa))))))

(defun u11-write (cpu u abits v)
  (declare (type u1100 cpu) (type (unsigned-byte 64) u v) (type (unsigned-byte 8) abits))
  (if (< u #o200)
      (if (and (/= (u1100-guard-p cpu) 0) (>= u #o100))
          (with-u1100 (raise :guard :address u))
          (setf (aref (u1100-cr cpu) u) (wrap 36 v)))
      (let ((pa (u1100-translate cpu u 2 abits)))
        (declare (type (unsigned-byte 32) pa))
        (when (= (u1100-exc cpu) 0)
          (u1100-set-word cpu pa v))))
  nil)

(defun u11-partial (w j qw)
  "the field J of word W, filled to 36 bits (QW 1: the quarter-word mode)"
  (declare (type (unsigned-byte 64) w) (type (unsigned-byte 8) j qw))
  (the (unsigned-byte 64)
       (case j
         (0 w)
         (1 (bit-field w 0 18))
         (2 (bit-field w 18 18))
         (3 (oc-sext (bit-field w 0 18) 18))
         (4 (if (= qw 1) (bit-field w 18 9) (oc-sext (bit-field w 18 18) 18)))
         (5 (if (= qw 1) (bit-field w 0 9) (oc-sext (bit-field w 0 12) 12)))
         (6 (if (= qw 1) (bit-field w 9 9) (oc-sext (bit-field w 12 12) 12)))
         (7 (if (= qw 1) (bit-field w 27 9) (oc-sext (bit-field w 24 12) 12)))
         (t (bit-field w (* 6 (- j 8)) 6)))))

(defun u11-insert (w v j qw)
  "word W with the field J replaced by V's low bits"
  (declare (type (unsigned-byte 64) w v) (type (unsigned-byte 8) j qw))
  (the (unsigned-byte 64)
       (case j
         (0 (wrap 36 v))
         ((1 3) (dpb v (byte 18 0) w))
         (2 (dpb v (byte 18 18) w))
         (4 (if (= qw 1) (dpb v (byte 9 18) w) (dpb v (byte 18 18) w)))
         (5 (if (= qw 1) (dpb v (byte 9 0) w) (dpb v (byte 12 0) w)))
         (6 (if (= qw 1) (dpb v (byte 9 9) w) (dpb v (byte 12 12) w)))
         (7 (if (= qw 1) (dpb v (byte 9 27) w) (dpb v (byte 12 24) w)))
         (t (dpb v (byte 6 (* 6 (- j 8))) w)))))

(defun u11-j (insn)
  "the partial word of INSN: its j field for f up to 070; for 071 to 077, where j is a part of the code,
   the whole word"
  (declare (type (unsigned-byte 64) insn))
  (the (unsigned-byte 8) (if (>= (bit-field insn 30 6) #o71) 0 (bit-field insn 26 4))))

(defun u11-operand (cpu insn abits qw)
  "the operand (U) of INSN by its j field: an immediate for j = 016 and 017"
  (declare (type u1100 cpu) (type (unsigned-byte 64) insn) (type (unsigned-byte 8) abits qw))
  (let ((j (u11-j insn)))
    (the (unsigned-byte 64)
         (if (>= j 14)
             (let ((v (if (= (bit-field insn 18 4) 0) (bit-field insn 0 18) (u11-ea cpu insn abits))))
               (declare (type (unsigned-byte 64) v))
               (if (/= (u1100-exc cpu) 0)
                   0
                   (if (= j 14) v (oc-sext v 18))))
             (let ((u (u11-ea cpu insn abits)))
               (cond ((/= (u1100-exc cpu) 0) 0)
                     ((< u #o200)
                      (if (and (/= (u1100-guard-p cpu) 0) (>= u #o100))
                          (progn (with-u1100 (raise :guard :address u)) 0)
                          (aref (u1100-cr cpu) u)))
                     (t (u11-partial (u11-read cpu u abits) j qw))))))))

(defun u11-store (cpu insn abits qw v)
  "V to (U) by INSN's j field; j = 016 and 017 store nothing"
  (declare (type u1100 cpu) (type (unsigned-byte 64) insn v) (type (unsigned-byte 8) abits qw))
  (let ((j (u11-j insn)))
    (when (< j 14)
      (let ((u (u11-ea cpu insn abits)))
        (when (= (u1100-exc cpu) 0)
          (if (or (< u #o200) (= j 0))
              (u11-write cpu u abits v)
              (let ((old (u11-read cpu u abits)))
                (when (= (u1100-exc cpu) 0)
                  (u11-write cpu u abits (u11-insert old v j qw)))))))))
  nil)

;;; ---- products, quotients, shifts ---------------------------------------------------------

(defun oc72 (hi lo)
  (declare (type (unsigned-byte 64) hi lo))
  (the (unsigned-byte 128) (logior (ash (wrap 128 hi) 36) lo)))

(defun oc72-neg (x)
  (declare (type (unsigned-byte 128) x))
  (the (unsigned-byte 128) (logxor x (- (ash (wrap 128 1) 72) 1))))

(defun u11-product (a u shift)
  "the 72-bit one's complement product of A and U, its magnitude shifted left SHIFT bits"
  (declare (type (unsigned-byte 64) a u) (type (unsigned-byte 8) shift))
  (let ((p (ash (* (wrap 128 (oc-mag a 36)) (wrap 128 (oc-mag u 36))) shift)))
    (declare (type (unsigned-byte 128) p))
    (the (unsigned-byte 128) (if (eq (oc-neg-p a 36) (oc-neg-p u 36)) p (oc72-neg p)))))

(defun u11-rot (x n w)
  "X of W bits rotated left N"
  (declare (type (unsigned-byte 128) x) (type (unsigned-byte 8) n w))
  (let ((m (- (ash (wrap 128 1) w) 1)) (k (mod n w)))
    (declare (type (unsigned-byte 128) m))
    (the (unsigned-byte 128) (logand m (logior (ash x k) (ash x (- k w)))))))

(defun u11-sra (x n)
  "X (36 bits) shifted right N, the sign filled"
  (declare (type (unsigned-byte 64) x) (type (unsigned-byte 8) n))
  (the (unsigned-byte 64) (if (oc-neg-p x 36) (logxor +m36+ (ash (logxor x +m36+) (- n))) (ash x (- n)))))

(defun u11-sra72 (x n)
  "X (72 bits) shifted right N, the sign filled; a count of 71 or more gives all sign bits"
  (declare (type (unsigned-byte 128) x) (type (unsigned-byte 8) n))
  (let ((k (min n 71)))
    (the (unsigned-byte 128) (if (= (ldb (byte 1 71) x) 1) (oc72-neg (ash (oc72-neg x) (- k))) (ash x (- k))))))

(defun u11-parity (x)
  "the parity of X: 0 even, 1 odd"
  (declare (type (unsigned-byte 64) x))
  (let ((p 0) (v x))
    (declare (type (unsigned-byte 64) v) (type (unsigned-byte 8) p))
    (loop while (/= v 0) do (setq p (logxor p (logand v 1)) v (ash v -1)))
    p))

(defun u11-norm-count (x w)
  "the left circular shifts of X (W bits) until bit W-1 differs from bit W-2; W-1 for +0 and -0"
  (declare (type (unsigned-byte 128) x) (type (unsigned-byte 8) w))
  (let ((n 0) (v x))
    (declare (type (unsigned-byte 8) n) (type (unsigned-byte 128) v))
    (loop while (and (< n (- w 1)) (= (ldb (byte 1 (- w 1)) v) (ldb (byte 1 (- w 2)) v)))
          do (setq v (u11-rot v 1 w) n (+ n 1)))
    n))

(defun u11-fields (x y w neg)
  "the half (W 18) or third (W 12) adds: each field of X plus the field of Y (NEG 1: minus), one's
   complement in the field, no designator ([U1108-R1] AH, ANH, AT, ANT)"
  (declare (type (unsigned-byte 64) x y) (type (unsigned-byte 8) w neg))
  (let ((r 0))
    (declare (type (unsigned-byte 64) r))
    (dotimes (k (floor 36 w))
      (let ((b (bit-field y (* k w) w)))
        (declare (type (unsigned-byte 64) b))
        (setq r (dpb (oc-add (bit-field x (* k w) w) (if (= neg 1) (oc-neg b w) b) w) (byte w (* k w)) r))))
    r))

(defun oc72-add (x y)
  "x + y in 72 bits, the subtractive adder"
  (declare (type (unsigned-byte 128) x y))
  (let* ((m (- (ash (wrap 128 1) 72) 1)) (c (logxor y m)))
    (declare (type (unsigned-byte 128) m c))
    (the (unsigned-byte 128) (if (>= x c) (- x c) (+ x (- m c))))))

(defun u11-add72 (cpu x y)
  "DA: x + y (72 bits), with the carry and the overflow"
  (declare (type u1100 cpu) (type (unsigned-byte 128) x y))
  (let ((r (oc72-add x y)) (sx (ldb (byte 1 71) x)) (sy (ldb (byte 1 71) y)))
    (declare (type (unsigned-byte 128) r))
    (with-u1100
      (set-reg psr (logior (logand (reg psr) (lognot 3))
                           (if (> (+ x y) (oc72-neg 0)) +d-carry+ 0)
                           (if (and (= sx sy) (/= (ldb (byte 1 71) r) sx)) +d-overflow+ 0))))
    r))

(defun u11-signed (mag neg w)
  "MAG with the sign NEG (1: minus) in W bits"
  (declare (type (unsigned-byte 128) mag) (type (unsigned-byte 8) neg w))
  (the (unsigned-byte 128) (if (= neg 1) (logxor mag (- (ash (wrap 128 1) w) 1)) mag)))

(defun u11-divide (cpu ai u kind)
  "DI (KIND 0), DSF (1) and DF (2) of the A at control register AI by U; a divide fault keeps the registers
   ([U1108-R1] 4, the divide faults)"
  (declare (type u1100 cpu) (type (unsigned-byte 8) ai kind) (type (unsigned-byte 64) u))
  (let* ((cr (u1100-cr cpu)) (hi (aref cr ai)) (lo (aref cr (+ ai 1)))
         (d72 (oc72 hi lo)) (sd (bit-at hi 35)) (su (bit-at u 35))
         (mu (wrap 128 (oc-mag u 36))) (ma (wrap 128 (oc-mag hi 36)))
         (md (if (= sd 1) (oc72-neg d72) d72)))
    (declare (type (unsigned-byte 64) hi lo) (type (unsigned-byte 128) d72 mu ma md))
    (if (case kind (0 (>= md (* mu (ash (wrap 128 1) 35)))) (t (<= mu ma)))
        (with-u1100 (raise :divide :address u))
        (case kind
          (0 (setf (aref cr ai) (wrap 36 (u11-signed (floor md mu) (logxor sd su) 36))
                   (aref cr (+ ai 1)) (wrap 36 (u11-signed (mod md mu) sd 36))))
          (1 (setf (aref cr (+ ai 1)) (wrap 36 (u11-signed (floor (ash ma 35) mu) (logxor sd su) 36))))
          (t (setf (aref cr ai) (wrap 36 (u11-signed (floor md (* 2 mu)) (logxor sd su) 36))
                   (aref cr (+ ai 1)) (wrap 36 (u11-signed (mod md (* 2 mu)) sd 36))))))
    nil))
