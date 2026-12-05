;; The lowering of fadd, fsub, fmul, ffma, fdiv and fsqrt on f32 and f64, and
;; of fcvt from f64 to f32, in
;; every rounding mode, and of their fflags (lw_ieee's fdir helpers,
;; tools/ctil/resolute/common/ctilrt.h), against the reference functions they
;; stand for, called in the same program: random operands from the ranges
;; where the helpers' choices change (zeros, subnormals and the smallest
;; normals, around 2^(emin+p), around 1, near overflow, infinities and NaNs;
;; significands all ones, one bit, a few top bits or random), second and third
;; operands near the first or near minus the product (cancellations,
;; alignments, ties), square roots mostly of positive numbers; for the
;; conversion a single's value, a tie between two singles, the doubles next
;; to a tie, a single with low bits added, and doubles around the smallest
;; and the largest singles. Each mode as a
;; constant and as a value read at run time. Lowered only (lower_fltdir):
;; evaluated, both sides are the reference.
(in-package :core)

(defvar *fd-state* #x9E3779B97F4A7C15)
(declaim (type u64 *fd-state*))
(defvar *fd-ops* (make-array 3 :element-type '(unsigned-byte 64) :initial-element 0))
(declaim (type (simple-array (unsigned-byte 64) (3)) *fd-ops*))
(defvar *fd-checks* 0)
(defvar *fd-bad* 0)
(declaim (type u64 *fd-checks* *fd-bad*))

;; 64 random bits (xorshift64*)
(defun fd-rand ()
  (let ((x *fd-state*))
    (setq x (logxor x (ash x -12)))
    (setq x (logxor x (wrap 64 (ash x 25))))
    (setq x (logxor x (ash x -27)))
    (setq *fd-state* x)
    (wrap 64 (* x #x2545F4914F6CDD1D))))

;; a float of width W from two random words: a sign, a biased exponent from
;; one of the ranges above, a significand of one of the patterns above
(defun fd-operand (w)
  (declare (type u8 w))
  (let* ((r (fd-rand)) (s (fd-rand))
         (wm (if (= w 32) 23 52)) (we (if (= w 32) 8 11))
         (top (- (ash 1 we) 1)) (x (bit-field r 8 12))
         (e (case (bit-field r 0 3)
              (0 (mod x 4))
              (1 (+ wm 2 -3 (mod x 7)))
              (2 (- top 1 (mod x 3)))
              (3 top)
              (t (+ (- (ash 1 (- we 1)) 9) (mod x 17)))))
         (m (case (bit-field r 3 3)
              (0 (- (ash 1 wm) 1))
              (1 0)
              (2 (ash 1 (mod x wm)))
              (3 (logand (bit-field s 0 wm) (- (ash 1 wm) (ash 1 (- wm 4)))))
              (t (bit-field s 0 wm)))))
    (logior (ash (bit-at r 6) (+ we wm)) (ash e wm) m)))

;; an operand near A: A itself, its negation, or either scaled down by up to
;; p + 3 binades, with a few low bits changed; or a fresh operand
(defun fd-near (w a)
  (declare (type u8 w) (type u64 a))
  (let* ((r (fd-rand)) (wm (if (= w 32) 23 52)) (we (if (= w 32) 8 11))
         (ef (bit-field a wm we)) (d (mod (bit-field r 0 8) (+ wm 5))))
    (if (or (= (bit-field r 8 2) 0) (<= ef d) (= ef (- (ash 1 we) 1)))
        (fd-operand w)
        (logxor (logior (ash (logxor (bit-at a (+ we wm)) (bit-at r 10)) (+ we wm))
                        (ash (- ef d) wm)
                        (bit-field a 0 wm))
                (logand (bit-field r 11 4) (- (ash 1 (mod (bit-field r 20 3) 5)) 1))))))

(defun fd-bad (id got want)
  (declare (type u8 id) (type u64 got want))
  (setq *fd-bad* (+ *fd-bad* 1))
  (when (<= *fd-bad* 20)
    (host-write-string "check ")
    (host-write-dec id)
    (host-write-string " of ")
    (host-write-hex (aref *fd-ops* 0) 16)
    (host-write-string " ")
    (host-write-hex (aref *fd-ops* 1) 16)
    (host-write-string " ")
    (host-write-hex (aref *fd-ops* 2) 16)
    (host-write-string ": ")
    (host-write-hex got 16)
    (host-write-string ", the reference ")
    (host-write-hex want 16)
    (host-newline)))

(defmacro fd-same (id got want)
  `(let ((g ,got) (w ,want))
     (setq *fd-checks* (+ *fd-checks* 1))
     (unless (= g w) (fd-bad ,id g w))))

;; OP's result and flags (tininess after and before rounding) in each
;; constant mode, then with the mode a value, against REF; the check's id
;; says which: 3 * the mode's code + 0 result, 1 flags, 2 flags before, and
;; 15 + 2 * the code + 0 result, 1 flags for the mode as a value
(defmacro fd-check (op ref fmt &rest args)
  (let ((fd (float-desc fmt)))
    `(progn
       ,@(loop for (kw code) in '((:rne 0) (:rtz 2) (:rup 3) (:rdn 4))
               append `((fd-same ,(* 3 code) (,op ,fmt ,kw ,@args) (,ref ,fd ,code ,@args 0))
                        (fd-same ,(+ (* 3 code) 1) (fflags ,op ,fmt ,kw ,@args) (,ref ,fd ,code ,@args 1))
                        (fd-same ,(+ (* 3 code) 2) (fflags ,op ,fmt ,kw ,@args :tiny :before)
                                 (,ref ,fd ,code ,@args 2))))
       (dotimes (rm 5)
         (fd-same (+ 15 (* 2 rm)) (,op ,fmt rm ,@args) (,ref ,fd rm ,@args 0))
         (fd-same (+ 16 (* 2 rm)) (fflags ,op ,fmt rm ,@args) (,ref ,fd rm ,@args 1))))))

(defmacro fd-define (name op ref fmt n)
  (let ((w (if (eq fmt :f32) 32 64)))
    `(defun ,name ()
       (let* ((a ,(if (= n 1)
                      `(let ((x (fd-operand ,w))) (if (= (bit-field (fd-rand) 0 2) 0) x (fabs ,fmt x)))
                      `(fd-operand ,w)))
              (b (if (= (bit-at (fd-rand) 0) 0) (fd-operand ,w) (fd-near ,w a)))
              (c ,(if (= n 3)
                      `(if (= (bit-at (fd-rand) 0) 0)
                           (fd-operand ,w)
                           (fd-near ,w (fneg ,fmt (ieee-mul ,(float-desc fmt) 0 a b 0))))
                      0)))
         (declare (type (unsigned-byte ,w) a b c))
         (setf (aref *fd-ops* 0) a (aref *fd-ops* 1) b (aref *fd-ops* 2) c)
         ,(case n
            (1 `(fd-check ,op ,ref ,fmt a))
            (2 `(fd-check ,op ,ref ,fmt a b))
            (t `(fd-check ,op ,ref ,fmt a b c)))))))

(fd-define fd-add32 fadd ieee-add :f32 2)
(fd-define fd-sub32 fsub ieee-sub :f32 2)
(fd-define fd-mul32 fmul ieee-mul :f32 2)
(fd-define fd-fma32 ffma ieee-fma :f32 3)
(fd-define fd-div32 fdiv ieee-div :f32 2)
(fd-define fd-sqrt32 fsqrt ieee-sqrt :f32 1)
(fd-define fd-add64 fadd ieee-add :f64 2)
(fd-define fd-sub64 fsub ieee-sub :f64 2)
(fd-define fd-mul64 fmul ieee-mul :f64 2)
(fd-define fd-fma64 ffma ieee-fma :f64 3)
(fd-define fd-div64 fdiv ieee-div :f64 2)
(fd-define fd-sqrt64 fsqrt ieee-sqrt :f64 1)

;; a double to convert to single: any double; a single's value (exact); a tie
;; between two singles; just past one; just under one; a single's value with
;; low bits; a double around the subnormal singles and the smallest normal one,
;; or around the largest
(defun fd-cvt-operand ()
  (let* ((r (fd-rand)) (d (fcvt :f64 :f32 :rne (fd-operand 32))))
    (declare (type u64 r d))
    (case (bit-field r 0 3)
      (0 (fd-operand 64))
      (1 d)
      (2 (logxor d (ash 1 28)))
      (3 (logxor d (logior (ash 1 28) (+ 1 (bit-field r 8 2)))))
      (4 (wrap 64 (- (logxor d (ash 1 28)) 1)))
      (5 (logxor d (bit-field r 8 29)))
      (t (logior (ash (bit-at r 6) 63)
                 (ash (if (= (bit-at r 7) 0) (+ 873 (mod (bit-field r 8 12) 30)) (+ 1148 (mod (bit-field r 8 12) 5))) 52)
                 (bit-field (fd-rand) 0 52))))))

;; the conversion's result and flags as FD-CHECK's, against the reference
(defmacro fd-check-cvt (a)
  (let ((fd (float-desc :f32)) (gd (float-desc :f64)))
    `(progn
       ,@(loop for (kw code) in '((:rne 0) (:rtz 2) (:rup 3) (:rdn 4))
               append `((fd-same ,(* 3 code) (fcvt :f32 :f64 ,kw ,a) (ieee-cvt ,fd ,gd ,code ,a 0))
                        (fd-same ,(+ (* 3 code) 1) (fflags fcvt :f32 :f64 ,kw ,a) (ieee-cvt ,fd ,gd ,code ,a 1))
                        (fd-same ,(+ (* 3 code) 2) (fflags fcvt :f32 :f64 ,kw ,a :tiny :before)
                                 (ieee-cvt ,fd ,gd ,code ,a 2))))
       (dotimes (rm 5)
         (fd-same (+ 15 (* 2 rm)) (fcvt :f32 :f64 rm ,a) (ieee-cvt ,fd ,gd rm ,a 0))
         (fd-same (+ 16 (* 2 rm)) (fflags fcvt :f32 :f64 rm ,a) (ieee-cvt ,fd ,gd rm ,a 1))))))

(defun fd-cvt ()
  (let ((a (fd-cvt-operand)))
    (declare (type u64 a))
    (setf (aref *fd-ops* 0) a (aref *fd-ops* 1) 0 (aref *fd-ops* 2) 0)
    (fd-check-cvt a)))

(defconstant +fd-sets+ 100000)

(define-entry main "main" ()
  (dotimes (i +fd-sets+)
    (fd-add32) (fd-sub32) (fd-mul32) (fd-fma32) (fd-div32) (fd-sqrt32)
    (fd-add64) (fd-sub64) (fd-mul64) (fd-fma64) (fd-div64) (fd-sqrt64)
    (fd-cvt))
  (host-write-dec +fd-sets+)
  (host-write-string " operand sets per operation and format, ")
  (host-write-dec *fd-checks*)
  (host-write-string " checks, ")
  (host-write-dec *fd-bad*)
  (host-write-string " differ")
  (host-newline))
