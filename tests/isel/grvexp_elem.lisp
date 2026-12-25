;;;; grvexp_elem.lisp - bounded elementary expansions (fex2, flg2, fsin, fcos) and grv-fapprox-exact-form.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defun gxe-eval (name bits)
  (declare (type u32 bits))
  (grv-reset)
  (let* ((k (grv-kind-number name))
         (n (grv-expand k (grv "const" :imm bits) 0 0)))
    (declare (type u32 k n))
    (unless (grv-const-p n)
      (error "grvexp_elem: ~A(#x~8,'0X) did not fold to constant" name bits))
    (grv-imm-of n)))

(defun gxe-check-exact (name bits want)
  (let ((got (gxe-eval name bits)))
    (unless (= got want)
      (error "grvexp_elem: ~A(#x~8,'0X) = #x~8,'0X, expected #x~8,'0X" name bits got want))))

(defun gxe-ulp-diff (a b)
  (let* ((sa (if (logbitp 31 a) (- (logand a #x7FFFFFFF)) (logand a #x7FFFFFFF)))
         (sb (if (logbitp 31 b) (- (logand b #x7FFFFFFF)) (logand b #x7FFFFFFF))))
    (abs (- sa sb))))

(defun gxe-test-elem ()
  ;; Exact IEEE special values
  (gxe-check-exact "fex2" #x00000000 #x3F800000) ; +0 -> 1.0
  (gxe-check-exact "fex2" #x80000000 #x3F800000) ; -0 -> 1.0
  (gxe-check-exact "fex2" #x7F800000 #x7F800000) ; +inf -> +inf
  (gxe-check-exact "fex2" #xFF800000 #x00000000) ; -inf -> +0
  (gxe-check-exact "fex2" #x7FC00001 #x7FC00000) ; NaN -> qNaN
  (gxe-check-exact "fex2" #x43000000 #x7F800000) ; 128.0 -> +inf
  (gxe-check-exact "fex2" #xC3150000 #x00000001) ; -149.0 -> 2^-149 (smallest subnormal)
  (gxe-check-exact "fex2" #xC3160000 #x00000000) ; -150.0 -> +0

  (gxe-check-exact "flg2" #x00000000 #xFF800000) ; +0 -> -inf
  (gxe-check-exact "flg2" #x80000000 #xFF800000) ; -0 -> -inf
  (gxe-check-exact "flg2" #x3F800000 #x00000000) ; 1.0 -> +0
  (gxe-check-exact "flg2" #x7F800000 #x7F800000) ; +inf -> +inf
  (gxe-check-exact "flg2" #xBF800000 #x7FC00000) ; -1.0 -> qNaN
  (gxe-check-exact "flg2" #x7FC00001 #x7FC00000) ; NaN -> qNaN
  (gxe-check-exact "flg2" #x00000001 #xC3150000) ; 2^-149 -> -149.0

  (gxe-check-exact "fsin" #x00000000 #x00000000) ; +0 -> +0
  (gxe-check-exact "fsin" #x80000000 #x80000000) ; -0 -> -0
  (gxe-check-exact "fsin" #x7F800000 #x7FC00000) ; +inf -> qNaN
  (gxe-check-exact "fsin" #xFF800000 #x7FC00000) ; -inf -> qNaN
  (gxe-check-exact "fsin" #x7FC00001 #x7FC00000) ; NaN -> qNaN

  (gxe-check-exact "fcos" #x00000000 #x3F800000) ; +0 -> 1.0
  (gxe-check-exact "fcos" #x80000000 #x3F800000) ; -0 -> 1.0
  (gxe-check-exact "fcos" #x7F800000 #x7FC00000) ; +inf -> qNaN
  (gxe-check-exact "fcos" #xFF800000 #x7FC00000) ; -inf -> qNaN
  (gxe-check-exact "fcos" #x7FC00001 #x7FC00000) ; NaN -> qNaN

  ;; Sampled accuracy bounds against grv-fold
  (let ((ex2-bad 0) (lg2-bad 0) (sin-bad 0) (cos-bad 0))
    (dolist (b '(#xC3148000 #xC2FC0000 #xC0600000 #xBF800000 #xBF000000 #xBE800000
                 #x3E800000 #x3F000000 #x3F800000 #x40490FDB #x42FE0000 #x42FFFF00))
      (let ((got (gxe-eval "fex2" b))
            (ref (ldb (byte 32 0) (grv-fold (grv-kind "fex2") b 0 0))))
        (when (> (gxe-ulp-diff got ref) 2) (incf ex2-bad))))
    (dolist (b '(#x00000001 #x00400000 #x00800000 #x3F000001 #x3F3504F3 #x3F7FFFFF
                 #x3F800001 #x3FB504F3 #x3FFFFFFF #x40000000 #x41200000 #x7F7FFFFF))
      (let ((got (gxe-eval "flg2" b))
            (ref (ldb (byte 32 0) (grv-fold (grv-kind "flg2") b 0 0))))
        (when (> (gxe-ulp-diff got ref) 2) (incf lg2-bad))))
    (dolist (b '(#x3F490FDB #x3FC90FDB #x40490FDB #x40C90FDB #xC0C90FDB
                 #x42C80000 #xC2C80000 #x439D1460 #xC39D1460))
      (let* ((gs (gxe-eval "fsin" b))
             (rs (ldb (byte 32 0) (grv-fold (grv-kind "fsin") b 0 0)))
             (gc (gxe-eval "fcos" b))
             (rc (ldb (byte 32 0) (grv-fold (grv-kind "fcos") b 0 0)))
             (ds (logand (fsub :f32 :rne gs rs) #x7FFFFFFF))
             (dc (logand (fsub :f32 :rne gc rc) #x7FFFFFFF)))
        ;; |err| < 2^-20 (#x35800000) across [-100pi, 100pi]
        (when (>= ds #x35800000) (incf sin-bad))
        (when (>= dc #x35800000) (incf cos-bad))))
    (unless (= (+ ex2-bad lg2-bad sin-bad cos-bad) 0)
      (error "grvexp_elem: accuracy failures ex2=~D lg2=~D sin=~D cos=~D" ex2-bad lg2-bad sin-bad cos-bad)))

  ;; grv-fapprox-exact-form accepts proved bounds and refuses tighter ones
  (unless (equal (grv-fapprox-exact-form '(fapprox :f32 :ulp 10 (fdiv :f32 :rne #x3F800000 x)))
                 '(fdiv :f32 :rne #x3F800000 x))
    (error "grvexp_elem: expected RCP :ulp 10 to unwrap"))
  (unless (null (grv-fapprox-exact-form '(fapprox :f32 :ulp 1 (fexp2 :f32 x))))
    (error "grvexp_elem: expected EX2 :ulp 1 to be refused"))
  ;; the bound in tenths of an ULP: the first that is met, and the one below it
  (dolist (c '(((fexp2 :f32 x) 11) ((flog2 :f32 x) 18) ((fdiv :f32 :rne #x3F800000 (fsqrt :f32 :rne x)) 15)))
    (unless (and (equal (grv-fapprox-exact-form `(fapprox :f32 :ulp ,(second c) ,(first c))) (first c))
                 (null (grv-fapprox-exact-form `(fapprox :f32 :ulp ,(- (second c) 1) ,(first c)))))
      (error "grvexp_elem: ~A is not taken from :ulp ~D on" (first (first c)) (second c))))
  (unless (null (grv-fapprox-exact-form '(fapprox :f32 :abs -250 (fsin :f32 x))))
    (error "grvexp_elem: expected SIN :abs -250 to be refused"))
  (unless (equal (grv-fapprox-exact-form
                  '(if c (fapprox :f32 :abs -205 (fsin :f32 x)) (fapprox :f32 :none 0 (fsin :f32 x))))
                 '(fsin :f32 x))
    (error "grvexp_elem: expected identical IF arms after fapprox unwrap to collapse"))

  ;; grv-exact-expand-fill marks the 8 exact/bounded kinds
  (let* ((base (make-array 256 :element-type '(unsigned-byte 8) :initial-element 0))
         (tbl (grv-exact-expand-fill base)))
    (dolist (nm '("fdiv" "frcp" "fsqrt" "frsq" "fex2" "flg2" "fsin" "fcos"))
      (unless (= (aref tbl (grv-kind-number nm)) 1)
        (error "grvexp_elem: grv-exact-expand-fill missed ~A" nm))))

  ;; fpow exp-0 guard: select(feq(b, 0), 1.0, exp2(b * log2(a)))
  (let ((base (make-array 256 :element-type '(unsigned-byte 8) :initial-element 0)))
    (labels ((eval-node (x pa pb)
               (let ((k (aref *grv-kind* x)))
                 (cond ((= k (grv-kind "const")) (grv-imm-of x))
                       ((= k (grv-kind "param")) (if (= (grv-imm-of x) 0) pa pb))
                       ((= k (grv-kind "fpow"))
                        (let* ((va (eval-node (grv-arg-of x 0) pa pb))
                               (vb (eval-node (grv-arg-of x 1) pa pb))
                               (lg (wrap 32 (grv-fold (grv-kind "flg2") va 0 0)))
                               (pr (wrap 32 (grv-fold (grv-kind "fmul") vb lg 0))))
                          (wrap 32 (grv-fold (grv-kind "fex2") pr 0 0))))
                       (t
                        (let* ((na (aref *grv-nargs* x))
                               (a (if (> na 0) (eval-node (grv-arg-of x 0) pa pb) 0))
                               (b (if (> na 1) (eval-node (grv-arg-of x 1) pa pb) 0))
                               (c (if (> na 2) (eval-node (grv-arg-of x 2) pa pb) 0)))
                          (wrap 32 (grv-fold k a b c))))))))
      ;; Dynamic exponent expands once (+feq +select +2 consts) and is idempotent
      (grv-reset)
      (let* ((s (grv "state0" :imm 0)) (a (grv "param" :imm 0)) (b (grv "param" :imm 1))
             (p (grv "fpow" a b)))
        (grv-root (grv "output" s p :imm 0))
        (let ((n0 *grv-n*))
          ;; guard-fpow = 0 leaves fpow untouched
          (unless (= (grv-expand-graph base 0) 0)
            (error "grvexp_elem: guard-fpow=0 must not expand fpow"))
          ;; guard-fpow = 1 guards fpow with one feq and one select
          (unless (= (grv-expand-graph base 0 1) 1)
            (error "grvexp_elem: dynamic fpow must expand"))
          (let ((n1 *grv-n*)
                (root-v (grv-arg-of (aref *grv-root* 0) 1)))
            (unless (<= (- n1 n0) 4)
              (error "grvexp_elem: guarded fpow grew by ~D nodes, expected <= 4" (- n1 n0)))
            ;; Evaluate guarded graph against exp2(b * log2(a)) model on 0^0, 0^pos, 0^neg, 0^NaN, x^0
            (dolist (tc '((#x00000000 #x00000000 #x3F800000) ; +0 ^ +0 -> 1.0
                          (#x00000000 #x80000000 #x3F800000) ; +0 ^ -0 -> 1.0
                          (#x80000000 #x00000000 #x3F800000) ; -0 ^ +0 -> 1.0
                          (#x80000000 #x80000000 #x3F800000) ; -0 ^ -0 -> 1.0
                          (#x40000000 #x00000000 #x3F800000) ; 2.0 ^ 0 -> 1.0
                          (#x7F800000 #x00000000 #x3F800000) ; +inf ^ 0 -> 1.0
                          (#xBF800000 #x00000000 #x3F800000) ; -1.0 ^ 0 -> 1.0
                          (#x00000000 #x3F000000 #x00000000) ; +0 ^ +0.5 -> +0
                          (#x00000000 #x3F800000 #x00000000) ; +0 ^ +1.0 -> +0
                          (#x00000000 #x40000000 #x00000000) ; +0 ^ +2.0 -> +0
                          (#x00000000 #x4019999A #x00000000) ; +0 ^ +2.4 -> +0
                          (#x80000000 #x3F800000 #x00000000) ; -0 ^ +1.0 -> +0
                          (#x80000000 #x40000000 #x00000000) ; -0 ^ +2.0 -> +0
                          (#x00000000 #xBF000000 #x7F800000) ; +0 ^ -0.5 -> +inf
                          (#x00000000 #xBF800000 #x7F800000) ; +0 ^ -1.0 -> +inf
                          (#x00000000 #xC0000000 #x7F800000) ; +0 ^ -2.0 -> +inf
                          (#x00000000 #xC2FFFE00 #x7F800000) ; +0 ^ -127.9961 -> +inf
                          (#x80000000 #xBF800000 #x7F800000) ; -0 ^ -1.0 -> +inf
                          (#x80000000 #xC0000000 #x7F800000))) ; -0 ^ -2.0 -> +inf
              (let ((got (eval-node root-v (first tc) (second tc))))
                (unless (= got (third tc))
                  (error "grvexp_elem: guarded fpow(#x~8,'0X, #x~8,'0X) = #x~8,'0X, expected #x~8,'0X"
                         (first tc) (second tc) got (third tc)))))
            (let ((got (eval-node root-v 0 #x7FC00000)))
              (unless (> (logand got #x7FFFFFFF) #x7F800000)
                (error "grvexp_elem: guarded fpow(0, NaN) did not produce NaN")))
            (unless (= (grv-expand-graph base 0 1) 0)
              (error "grvexp_elem: guarded fpow must be idempotent"))
            (unless (= *grv-n* n1)
              (error "grvexp_elem: second fpow expand changed graph size")))))
      ;; Re-expanding when another kind (fsub) expands does not double-guard fpow
      (let ((tbl (make-array 256 :element-type '(unsigned-byte 8) :initial-element 0)))
        (setf (aref tbl (grv-kind-number "fsub")) 1)
        (grv-reset)
        (let* ((s (grv "state0" :imm 0)) (a (grv "param" :imm 0)) (b (grv "param" :imm 1))
               (p (grv "fpow" a b)) (q (grv "fsub" p a)))
          (grv-root (grv "output" s q :imm 0))
          (unless (= (grv-expand-graph base 0 1) 1)
            (error "grvexp_elem: fpow+fsub first expand must expand fpow"))
          (unless (= (grv-expand-graph tbl 0 1) 1)
            (error "grvexp_elem: fpow+fsub second expand must expand fsub"))
          (let ((nsel 0))
            (dotimes (i *grv-n*)
              (when (and (grv-live-p i) (= (aref *grv-kind* i) (grv-kind "select")))
                (incf nsel)))
            (unless (= nsel 1)
              (error "grvexp_elem: expected 1 select after fsub rebuild, got ~D" nsel)))
          (unless (= (grv-expand-graph tbl 0 1) 0)
            (error "grvexp_elem: fpow+fsub third expand must be idempotent"))))
      ;; Safe non-zero constant exponents (sRGB 1/2.4, 2.4, and negative -2.0) stay untouched
      (dolist (exp-bits '(#x3ED55555 #x4019999A #xC0000000))
        (grv-reset)
        (let* ((s (grv "state0" :imm 0)) (a (grv "param" :imm 0))
               (p (grv "fpow" a (grv "const" :imm exp-bits))))
          (grv-root (grv "output" s p :imm 0))
          (let ((n0 *grv-n*))
            (unless (= (grv-expand-graph base 0 1) 0)
              (error "grvexp_elem: safe const exponent #x~8,'0X must not expand" exp-bits))
            (unless (= *grv-n* n0)
              (error "grvexp_elem: safe const exponent #x~8,'0X changed graph size" exp-bits)))))
      ;; Constant exponent +0 and -0 fold to 1.0 (only when guard-fpow = 1)
      (dolist (zbits '(#x00000000 #x80000000))
        (grv-reset)
        (let* ((s (grv "state0" :imm 0)) (a (grv "param" :imm 0))
               (p (grv "fpow" a (grv "const" :imm zbits))))
          (grv-root (grv "output" s p :imm 0))
          (unless (= (grv-expand-graph base 0) 0)
            (error "grvexp_elem: guard-fpow=0 must not fold fpow(a, 0)"))
          (unless (= (grv-expand-graph base 0 1) 1)
            (error "grvexp_elem: fpow(a, #x~8,'0X) must expand" zbits))
          (let ((v (grv-arg-of (aref *grv-root* 0) 1)))
            (unless (and (grv-const-p v) (= (grv-imm-of v) #x3F800000))
              (error "grvexp_elem: fpow(a, #x~8,'0X) did not fold to 1.0" zbits)))))))
  (host-write-string "grvexp_elem: ok")
  (host-newline)
  nil)

(gxe-test-elem)
