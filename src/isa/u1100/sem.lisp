;;;; sem.lisp - the UNIVAC 1100's instructions: one table of codes, each a body for the models that have it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The word: f 35-30, j 29-26, a 25-22, x 21-18, h 17, i 16, u 15-0
;;;; ([U1108-R1] 5, [U1107] 3). For f up to 070, f alone is the code; for
;;;; 071 to 077, f and j. The table is written by hand from [U1108-R1]
;;;; Appendix E and [U1107] Appendix A: the OCR of both tables is too poor
;;;; for a generator (README.md).
;;;;
;;;; Refused, each with its exception (state.lisp) and a name in README.md:
;;;;   :float   076, the floating point: the residues of [U1107] and
;;;;            [U1108-R1] disagree for one pair of inputs
;;;;   :io      075, the I/O channels: no channel is described
;;;;   :guard   the privileged codes (PAIJ, SCN, LPS, LSL, III, ALRM, EDC,
;;;;            DDC, SIL, LCR, LLA, TS): no guard mode, no SLR, no second CPU
;;;;   :refused the searches (062 to 067, 071-00 to 07), BT (022), and the
;;;;            1107's own WAIT, LMLR, SFSH, IXJP, 042 and 043: the sources
;;;;            read do not settle their registers after the operation

(in-package :isa.u1100)

;;; ---- the body's words --------------------------------------------------------------------

(defmacro ab () `(model-value :addr-bits))
(defmacro qw () `(feature-case (:u1108 (if (= (logand (reg psr) +psr-qw+) 0) 0 1)) (t 0)))
(defmacro opnd () `(u11-operand cpu insn (ab) (qw)))
(defmacro eff-addr () `(u11-ea cpu insn (ab)))
(defmacro store (v) `(u11-store cpu insn (ab) (qw) ,v))
(defmacro ga () `(reg cr (u1100-a cpu a)))
(defmacro put-a (v) `(set-reg cr (u1100-a cpu a) (wrap 36 ,v)))
(defmacro ga1 () `(reg cr (+ (u1100-a cpu a) 1)))
(defmacro put-a1 (v) `(set-reg cr (+ (u1100-a cpu a) 1) (wrap 36 ,v)))
(defmacro put-a2 (v) `(set-reg cr (+ (u1100-a cpu a) 2) (wrap 36 ,v)))
(defmacro gx () `(reg cr (u1100-x cpu a)))
(defmacro put-x (v) `(set-reg cr (u1100-x cpu a) (wrap 36 ,v)))
(defmacro gr () `(reg cr (u1100-r cpu a)))
(defmacro put-r (v) `(set-reg cr (u1100-r cpu a) (wrap 36 ,v)))
(defmacro r2 () `(reg cr (u1100-r cpu 2)))
(defmacro skip () `(branch-to (+ (insn-pc) 2)))
(defmacro next-p () `(wrap 18 (+ (insn-pc) 1)))
(defmacro d-bit (d) `(logand (reg psr) ,d))
(defmacro refuse (kind) `(progn (raise ,kind :address insn) (branch-to (insn-pc))))
(defmacro a72 () `(oc72 (ga) (ga1)))
(defmacro put-a72 (v) `(let ((v ,v)) (put-a (wrap 36 (ash v -36))) (put-a1 (wrap 36 v))))
(defmacro u72 () `(let ((u (eff-addr))) (oc72 (u11-read cpu u (ab)) (u11-read cpu (+ u 1) (ab)))))

;;; ---- the table ---------------------------------------------------------------------------
;;;
;;; (defu11 NAME F J (:only FEATURE) BODY...): J nil for a code of F alone

(defmacro defu11 (name f j &rest opts-and-body)
  (let* ((only (when (and (consp (car opts-and-body)) (eq (caar opts-and-body) :only))
                 (cadr (pop opts-and-body))))
         (enc (if j
                  (format nil "~6,'0B~4,'0B a:4 x:4 h:1 i:1 u:16" f j)
                  (format nil "~6,'0B j:4 a:4 x:4 h:1 i:1 u:16" f))))
    `(progn
       ,@(loop for m in (u1100-models)
               collect `(definsn ,(u1100-model-isa m) ,name ,enc
                          ,@(when only `((:feature ,only)))
                          ,@opts-and-body))
       ',name)))

;;; stores (01 to 06): only the field of j changes ([U1108-R1] Fig. 5-2)
(defu11 sa 1 nil (store (ga)))
(defu11 sna 2 nil (store (oc-neg (ga) 36)))
(defu11 sma 3 nil (store (oc-mag (ga) 36)))
(defu11 sr 4 nil (store (gr)))
(defu11 sz 5 nil (store 0))
(defu11 sx 6 nil (store (gx)))

;;; loads and adds (010 to 021); the adds set D0 and D1 ([U1108-R1] 4)
(defu11 la #o10 nil (put-a (opnd)))
(defu11 lna #o11 nil (put-a (oc-neg (opnd) 36)))
(defu11 lma #o12 nil (put-a (oc-mag (opnd) 36)))
(defu11 lnma #o13 nil (put-a (oc-neg (oc-mag (opnd) 36) 36)))
(defu11 aa #o14 nil (put-a (u11-add cpu (ga) (opnd))))
(defu11 ana #o15 nil (put-a (u11-add cpu (ga) (oc-neg (opnd) 36))))
(defu11 ama #o16 nil (put-a (u11-add cpu (ga) (oc-mag (opnd) 36))))
(defu11 anma #o17 nil (put-a (u11-add cpu (ga) (oc-neg (oc-mag (opnd) 36) 36))))
(defu11 au #o20 nil (put-a1 (u11-add cpu (ga) (opnd))))
(defu11 anu #o21 nil (put-a1 (u11-add cpu (ga) (oc-neg (opnd) 36))))
(defu11 bt #o22 nil (refuse :refused))
(defu11 lr #o23 nil (put-r (opnd)))
(defu11 ax #o24 nil (put-x (u11-add cpu (gx) (opnd))))
(defu11 anx #o25 nil (put-x (u11-add cpu (gx) (oc-neg (opnd) 36))))
(defu11 lxm #o26 nil (put-x (dpb (opnd) (byte 18 0) (gx))))
(defu11 lx #o27 nil (put-x (opnd)))

;;; multiply and divide (030 to 036)
(defu11 mi #o30 nil (put-a72 (u11-product (ga) (opnd) 0)))
(defu11 msi #o31 nil (put-a (wrap 36 (u11-product (ga) (opnd) 0))))
(defu11 mf #o32 nil (put-a72 (u11-product (ga) (opnd) 1)))
(defu11 di #o34 nil (u11-divide cpu (u1100-a cpu a) (opnd) 0))
(defu11 dsf #o35 nil (u11-divide cpu (u1100-a cpu a) (opnd) 1))
(defu11 df #o36 nil (u11-divide cpu (u1100-a cpu a) (opnd) 2))

;;; logic (040 to 043): the result to A+1 on the 1108; the 1107's selective set and complement are OR and XOR
(defu11 or #o40 nil (put-a1 (logior (ga) (opnd))))
(defu11 xor #o41 nil (put-a1 (logxor (ga) (opnd))))
(defu11 and #o42 nil (:only :u1108) (put-a1 (logand (ga) (opnd))))
(defu11 mlu #o43 nil (:only :u1108)
  ;; A where R2 has a 1, U elsewhere: [U1108-66] 7's worked example
  (let ((u (opnd)) (m (r2))) (put-a1 (logior (logand (ga) m) (logand u (logxor m +m36+))))))
(defu11 scl #o42 nil (:only :u1107) (refuse :refused))
(defu11 ssu #o43 nil (:only :u1107) (refuse :refused))

;;; tests (044 to 061): a skip of the next instruction
(defu11 tep #o44 nil (when (= (u11-parity (logand (opnd) (ga))) 0) (skip)))
(defu11 top #o45 nil (when (= (u11-parity (logand (opnd) (ga))) 1) (skip)))
(defu11 lxi #o46 nil (:only :u1108) (put-x (dpb (opnd) (byte 18 18) (gx))))
(defu11 tlem #o47 nil
  (let* ((u (bit-field (opnd) 0 18)) (x (gx)))
    (when (<= u (bit-field x 0 18)) (skip))
    (put-x (dpb (oc-add (bit-field x 0 18) (bit-field x 18 18) 18) (byte 18 0) x))))
(defu11 tz #o50 nil (let ((u (opnd))) (when (or (= u 0) (= u +m36+)) (skip))))
(defu11 tnz #o51 nil (let ((u (opnd))) (unless (or (= u 0) (= u +m36+)) (skip))))
(defu11 te #o52 nil (when (= (opnd) (ga)) (skip)))
(defu11 tne #o53 nil (unless (= (opnd) (ga)) (skip)))
(defu11 tle #o54 nil (when (<= (oc-key (opnd)) (oc-key (ga))) (skip)))
(defu11 tg #o55 nil (when (> (oc-key (opnd)) (oc-key (ga))) (skip)))
(defu11 tw #o56 nil
  (let ((u (oc-key (opnd)))) (when (and (< (oc-key (ga)) u) (<= u (oc-key (ga1)))) (skip))))
(defu11 tnw #o57 nil
  (let ((u (oc-key (opnd)))) (unless (and (< (oc-key (ga)) u) (<= u (oc-key (ga1)))) (skip))))
(defu11 tp #o60 nil (when (= (bit-at (opnd) 35) 0) (skip)))
(defu11 tn #o61 nil (when (= (bit-at (opnd) 35) 1) (skip)))

;;; the searches (062 to 067, 071-00 to 07): refused
(defu11 se #o62 nil (refuse :refused))
(defu11 sne #o63 nil (refuse :refused))
(defu11 sle #o64 nil (refuse :refused))
(defu11 sg #o65 nil (refuse :refused))
(defu11 sw #o66 nil (refuse :refused))
(defu11 snw #o67 nil (refuse :refused))
(defu11 mse #o71 0 (refuse :refused))
(defu11 msne #o71 1 (refuse :refused))
(defu11 msle #o71 2 (refuse :refused))
(defu11 msg #o71 3 (refuse :refused))
(defu11 msw #o71 4 (refuse :refused))
(defu11 msnw #o71 5 (refuse :refused))
(defu11 masl #o71 6 (:only :u1108) (refuse :refused))
(defu11 masg #o71 7 (:only :u1108) (refuse :refused))

;;; JGD (070): ja, j's low 3 bits and a, a control register; a jump when it is above zero, then one less
(defu11 jgd #o70 nil (:only :u1108)
  (let* ((r (logior (ash (logand j 7) 4) a)) (v (reg cr r)))
    (unless (or (= (bit-at v 35) 1) (= v 0)) (branch-to (eff-addr)))
    (set-reg cr r (oc-add v (oc-neg 1 36) 36))))
(defu11 ixjp #o70 nil (:only :u1107) (refuse :refused))

;;; double precision (071-10 to 17, the 1108)
(defu11 da #o71 #o10 (:only :u1108) (put-a72 (u11-add72 cpu (a72) (u72))))
(defu11 dan #o71 #o11 (:only :u1108) (put-a72 (u11-add72 cpu (a72) (oc72-neg (u72)))))
(defu11 ds #o71 #o12 (:only :u1108)
  (let ((u (eff-addr))) (u11-write cpu u (ab) (ga)) (u11-write cpu (+ u 1) (ab) (ga1))))
(defu11 dl #o71 #o13 (:only :u1108) (put-a72 (u72)))
(defu11 dln #o71 #o14 (:only :u1108) (put-a72 (oc72-neg (u72))))
(defu11 dlm #o71 #o15 (:only :u1108)
  (let ((v (u72))) (put-a72 (if (= (bit-at (ash v -36) 35) 1) (oc72-neg v) v))))
(defu11 djz #o71 #o16 (:only :u1108)
  (let ((v (a72))) (when (or (= v 0) (= v (oc72-neg 0))) (branch-to (eff-addr)))))
(defu11 dte #o71 #o17 (:only :u1108) (when (= (u72) (a72)) (skip)))

;;; 072: the jumps that keep P, the half and third adds, EX, ER
(defu11 wait #o72 0 (:only :u1107) (refuse :refused))
(defu11 slj #o72 1
  (let ((u (eff-addr)))
    (when (= (u1100-exc cpu) 0)
      (let ((nv (if (< u #o200) (next-p) (dpb (next-p) (byte 18 0) (u11-read cpu u (ab))))))
        (when (= (u1100-exc cpu) 0)
          (u11-write cpu u (ab) nv)
          (when (= (u1100-exc cpu) 0)
            (branch-to (+ u 1))))))))
(defu11 jps #o72 2 (let ((v (ga))) (put-a (u11-rot v 1 36)) (when (= (bit-at v 35) 0) (branch-to (eff-addr)))))
(defu11 jns #o72 3 (let ((v (ga))) (put-a (u11-rot v 1 36)) (when (= (bit-at v 35) 1) (branch-to (eff-addr)))))
(defu11 ah #o72 4 (put-a (u11-fields (ga) (opnd) 18 0)))
(defu11 anh #o72 5 (put-a (u11-fields (ga) (opnd) 18 1)))
(defu11 at #o72 6 (put-a (u11-fields (ga) (opnd) 12 0)))
(defu11 ant #o72 7 (put-a (u11-fields (ga) (opnd) 12 1)))
(defu11 ex #o72 #o10
  (let ((u (eff-addr)))
    (if (= (u1100-sys-mode cpu) 0)
        (setf (u1100-ex cpu) 1 (u1100-exw cpu) (u1100-word cpu (bit-field u 0 (ab))))
        (let ((w (u1100-sys-fetch cpu (bit-field u 0 (ab)) (ab))))
          (when (= (u1100-exc cpu) 0)
            (setf (u1100-ex cpu) 1 (u1100-exw cpu) w))))))
(defu11 er #o72 #o11 (:only :u1108) (raise :er :address insn))
(defu11 lmlr #o72 #o11 (:only :u1107) (refuse :refused))
(defu11 paij #o72 #o13 (:only :u1108)
  (if (= (u1100-sys-mode cpu) 0) (refuse :guard) (u1100-sys-paij cpu (eff-addr) insn)))
(defu11 scn #o72 #o14 (:only :u1108)
  (if (= (u1100-sys-mode cpu) 0) (refuse :guard) (u1100-sys-scn cpu (eff-addr) (ab) insn)))
(defu11 lps #o72 #o15 (:only :u1108)
  (if (= (u1100-sys-mode cpu) 0) (refuse :guard) (u1100-sys-lps cpu (eff-addr) (ab) insn)))
(defu11 lsl #o72 #o16 (:only :u1108)
  (if (= (u1100-sys-mode cpu) 0) (refuse :guard) (u1100-sys-lsl cpu (eff-addr) (ab) insn)))

;;; 073: the shifts, the count U's bits 6 to 0 ([U1108-R1] 6-54 to 6-60); a count above 72 is undefined
(defmacro shift-count () `(bit-field (eff-addr) 0 7))
(defu11 ssc #o73 0 (let ((n (shift-count))) (put-a (if (> n 72) (undefined 36) (u11-rot (ga) (- 36 (mod n 36)) 36)))))
(defu11 dsc #o73 1 (let ((n (shift-count))) (put-a72 (if (> n 72) (undefined 72) (u11-rot (a72) (- 72 (mod n 72)) 72)))))
(defu11 ssl #o73 2 (let ((n (shift-count))) (put-a (if (> n 72) (undefined 36) (ash (ga) (- (min n 36)))))))
(defu11 dsl #o73 3 (let ((n (shift-count))) (put-a72 (if (> n 72) (undefined 72) (ash (a72) (- n))))))
(defu11 ssa #o73 4
  (let ((n (shift-count))) (put-a (if (> n 72) (undefined 36) (u11-sra (ga) (min n 35))))))
(defu11 dsa #o73 5
  (let ((n (shift-count))) (put-a72 (if (> n 72) (undefined 72) (u11-sra72 (a72) n)))))
(defu11 lsc #o73 6 (:only :u1108)
  (let* ((v (opnd)) (n (u11-norm-count v 36))) (put-a (u11-rot v n 36)) (put-a1 n)))
(defu11 sfsh #o73 6 (:only :u1107) (refuse :refused))
(defu11 dlsc #o73 7 (:only :u1108)
  (let* ((v (u72)) (n (u11-norm-count v 72))) (put-a72 (u11-rot v n 72)) (put-a2 n)))
(defu11 lssc #o73 #o10 (:only :u1108) (let ((n (shift-count))) (put-a (if (> n 72) (undefined 36) (u11-rot (ga) n 36)))))
(defu11 ldsc #o73 #o11 (:only :u1108) (let ((n (shift-count))) (put-a72 (if (> n 72) (undefined 72) (u11-rot (a72) n 72)))))
(defu11 lssl #o73 #o12 (:only :u1108)
  (let ((n (shift-count))) (put-a (if (> n 72) (undefined 36) (wrap 36 (ash (ga) (min n 36)))))))
(defu11 ldsl #o73 #o13 (:only :u1108)
  (let ((n (shift-count))) (put-a72 (if (> n 72) (undefined 72) (wrap 72 (ash (a72) n))))))
(defu11 iii #o73 #o14 (:only :u1108)
  (if (= (u1100-sys-mode cpu) 0) (refuse :guard) (u1100-sys-iii cpu (eff-addr) insn)))
(defu11 sil #o73 #o15 (:only :u1108)
  (if (= (u1100-sys-mode cpu) 0) (refuse :guard) (u1100-sys-sil cpu (eff-addr) (ab) insn)))
(defu11 lcr #o73 #o16 (:only :u1108)
  (if (= (u1100-sys-mode cpu) 0) (refuse :guard) (u1100-sys-lcr cpu (eff-addr) (ab) insn)))
(defu11 ts #o73 #o17 (:only :u1108)
  (if (= (u1100-sys-mode cpu) 0) (refuse :guard) (u1100-sys-ts cpu (eff-addr) (ab))))

;;; 074: the jumps
(defu11 jz #o74 0 (let ((v (ga))) (when (or (= v 0) (= v +m36+)) (branch-to (eff-addr)))))
(defu11 jnz #o74 1 (let ((v (ga))) (unless (or (= v 0) (= v +m36+)) (branch-to (eff-addr)))))
(defu11 jp #o74 2 (when (= (bit-at (ga) 35) 0) (branch-to (eff-addr))))
(defu11 jn #o74 3 (when (= (bit-at (ga) 35) 1) (branch-to (eff-addr))))
;; J with a = 0; JK with a jump key: no key is set (no console is described)
(defu11 j #o74 4 (let ((u (eff-addr))) (when (= a 0) (branch-to u))))
;; HJ with a = 0 stops, P at U; HKJ with a key: no key is set, so it jumps
(defu11 hj #o74 5 (let ((u (eff-addr))) (branch-to u) (when (= a 0) (raise :halt :address u))))
(defu11 nop #o74 6 (eff-addr))
;; AAIJ: privileged in system mode; clears interrupt lockout and jumps to U
(defu11 aaij #o74 7
  (if (= (u1100-sys-mode cpu) 0)
      (branch-to (eff-addr))
      (u1100-sys-aaij cpu (eff-addr) insn)))
(defu11 jnb #o74 #o10 (when (= (bit-at (ga) 0) 0) (branch-to (eff-addr))))
(defu11 jb #o74 #o11 (when (= (bit-at (ga) 0) 1) (branch-to (eff-addr))))
(defu11 jmgi #o74 #o12
  (let* ((u (eff-addr)) (x (gx)) (m (bit-field x 0 18)))
    (unless (or (= (bit-at m 17) 1) (= m 0)) (branch-to u))
    (put-x (dpb (oc-add m (bit-field x 18 18) 18) (byte 18 0) x))))
(defu11 lmj #o74 #o13 (let ((u (eff-addr))) (put-x (dpb (next-p) (byte 18 0) (gx))) (branch-to u)))
(defu11 jo #o74 #o14 (unless (= (d-bit +d-overflow+) 0) (branch-to (eff-addr))))
(defu11 jno #o74 #o15 (when (= (d-bit +d-overflow+) 0) (branch-to (eff-addr))))
(defu11 jc #o74 #o16 (unless (= (d-bit +d-carry+) 0) (branch-to (eff-addr))))
(defu11 jnc #o74 #o17 (when (= (d-bit +d-carry+) 0) (branch-to (eff-addr))))

;;; 075 (I/O channels: system-mode channel dispatch, refused in legacy mode) and 076 (float: refused)
(defmacro defu11-io (&rest js)
  `(progn ,@(mapcar (lambda (j)
                      `(defu11 ,(intern (format nil "IO-75-~2,'0O" j) :isa.u1100) #o75 ,j
                         (if (= (u1100-sys-mode cpu) 0)
                             (refuse :io)
                             (u1100-sys-io cpu ,j a (eff-addr) (ab) insn))))
                    js)))
(defmacro defu11-refused (f kind &rest js)
  `(progn ,@(mapcar (lambda (j) `(defu11 ,(intern (format nil "~A-~2,'0O-~2,'0O" kind f j) :isa.u1100) ,f ,j
                                   (refuse ,kind)))
                    js)))
(defu11-io 0 1 2 3 4 5 6 7 #o10 #o11 #o12 #o13 #o14 #o15 #o16 #o17)
(defu11-refused #o76 :float 0 1 2 3 4 5 6 7 #o10 #o11 #o12 #o13 #o14 #o15 #o16 #o17)
