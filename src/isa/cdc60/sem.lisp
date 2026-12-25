;;;; sem.lisp - the CDC 60-bit CP's semantics: every instruction of ops.lisp, per [C170HR] section 4.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each body names its page of [C170HR] (60420000 rev J). Where the
;;;; manual leaves a case open the behaviour is [DTCYBER] cpu.c's, said so.

(in-package :isa.cdc60)

;;; ---- 00, 01: stop, return jump, extended memory, exchange ------------------------------

;; 4-6: the program stop. A 6000 stops ([DTCYBER] cpOp00: IsSeries6x00); a
;; 170 makes an error exit (table 5-7), and stops in monitor mode
(defc60 ps
  (if (or (eq (model-value :series) :s6000) (= (cdc60-mf cpu) 1))
      (progn (setf (cdc60-stop cpu) +stop-ps+) (branch-to (insn-pc)))
      (error-exit)))

;; 4-7: RJ K: the word 0400 0000 P+1 (an EQ B0 B0 back) at K, then K + 1
(defc60 rj
  (if (in-range-p q)
      (cm-store (cm-abs q) (logior (ash #o0400 48) (ash (wrap 18 (+ (p-word) 1)) 30)))
      (exit-condition +exit-address+))
  (jump (+ q 1)))

;; 4-8 (011, 012): block copies between central and extended memory: Bj + K
;; words, CM from A0, ECS from X0 (low 30 bits); a full copy goes on at the
;; next word, an aborted one at the next instruction (the lower half). The
;; instruction must be the word's upper half ([DTCYBER] cpuEcsTransfer).
;; In sys-mode = 1, routes through built-in ECS/LCM relocation (mmu.lisp).
(defmacro ecs-block (write)
  `(if (/= (cdc60-sys-mode cpu) 0)
       (if (/= (logand (insn-pc) 3) 0)
           (error-exit)
           (let ((r (cdc60-sys-ecs-block cpu ,write (ar 0) (ldb (byte 30 0) (xr 0)) (add18 (br j) q) (rawidth))))
             (cond ((= r 0) (exit-condition +exit-address+))
                   ((= r 1) (jump (+ (p-word) 1))))))
       (feature-case
         (:lcm (refuse +refused-lcm+))
         (t (if (/= (logand (insn-pc) 3) 0)
                (error-exit)
                (let ((r (cdc60-ecs-block cpu ,write (ar 0) (ldb (byte 30 0) (xr 0)) (add18 (br j) q))))
                  (cond ((= r 2) (error-exit))
                        ((= r 1) (jump (+ (p-word) 1))))))))))

(defc60 rl (ecs-block 0))
(defc60 wl (ecs-block 1))

;; 4-9 (013): the exchange jump. Out of monitor mode, to the package at MA
;; and into it; in monitor mode, to Bj + K and out. P + 1 is the P saved.
;; It must be the word's upper half ([DTCYBER] cpOp01 case 3)
(defc60 xj
  (if (/= (cdc60-sys-mode cpu) 0)
      (if (/= (logand (insn-pc) 3) 0)
          (error-exit)
          (let ((orig-pc (cdc60-pc cpu)))
            (setf (cdc60-pc cpu) (ash (wrap 18 (+ (p-word) 1)) 2))
            (when (= (cdc60-cej-mej cpu (add18 (br j) q)) 0)
              (setf (cdc60-pc cpu) orig-pc)
              (error-exit))))
      (feature-case
        (:lcm (refuse +refused-lcm+))
        (t (if (/= (logand (insn-pc) 3) 0)
               (error-exit)
               (progn
                 (setf (cdc60-pc cpu) (ash (wrap 18 (+ (p-word) 1)) 2))
                 (cdc60-exchange cpu (if (= (cdc60-mf cpu) 1) (add18 (br j) q) (cdc60-ma cpu)) 1)))))))

;; 014, 015 (the 800 series [DTCYBER] cpuEcsWord; the 7600's LCM): one word,
;; Xj from or to extended memory at Xk
(defc60 rxe
  (let ((r (if (/= (cdc60-sys-mode cpu) 0)
               (cdc60-sys-ecs-word cpu 0 (xr k) 0)
               (cdc60-ecs-word cpu 0 (xr k) 0))))
    (if (> r +m60+) (error-exit) (set-x j r))))
(defc60 wxe
  (let ((r (if (/= (cdc60-sys-mode cpu) 0)
               (cdc60-sys-ecs-word cpu 1 (xr k) (xr j))
               (cdc60-ecs-word cpu 1 (xr k) (xr j)))))
    (when (> r +m60+) (error-exit))))

;; 016 (the 800 series): the microsecond clock to Xj
(defc60 rc (set-x j (cdc60-clock cpu)))

;;; ---- 02-07: jumps ---------------------------------------------------------------------

;; 4-11: JP Bi + K
(defc60 jp (jump (add18 (br i) q)))

;; 4-12, 4-13: branches on Xj: zero (either zero), positive (bit 59), in
;; range (not 3777 or 4000), definite (not 1777 or 6000)
(defmacro xexp () `(ldb (byte 12 48) (xr j)))
(defc60 jzr (when (or (= (xr j) 0) (= (xr j) +m60+)) (jump q)))
(defc60 jnz (unless (or (= (xr j) 0) (= (xr j) +m60+)) (jump q)))
(defc60 jpl (when (= (bit-at (xr j) 59) 0) (jump q)))
(defc60 jng (when (= (bit-at (xr j) 59) 1) (jump q)))
(defc60 jir (unless (or (= (xexp) #o3777) (= (xexp) #o4000)) (jump q)))
(defc60 jor (when (or (= (xexp) #o3777) (= (xexp) #o4000)) (jump q)))
(defc60 jdf (unless (or (= (xexp) #o1777) (= (xexp) #o6000)) (jump q)))
(defc60 jid (when (or (= (xexp) #o1777) (= (xexp) #o6000)) (jump q)))

;; 4-14: branches on Bi against Bj: equal and unequal bit for bit; less
;; than in one's complement order (unlike signs by the sign, like signs by
;; the difference's sign; +0 is not less than -0's form 777777 though equal
;; in value: [DTCYBER] cpOp06, cpOp07)
(defmacro b-less ()
  `(let ((si (bit-at (br i) 17)) (sj (bit-at (br j) 17)))
     (or (and (= si 1) (= sj 0))
         (and (= si sj) (= (bit-at (sub18 (br i) (br j)) 17) 1)))))
(defc60 jeq (when (= (br i) (br j)) (jump q)))
(defc60 jne (when (/= (br i) (br j)) (jump q)))
(defc60 jge (unless (b-less) (jump q)))
(defc60 jlt (when (b-less) (jump q)))

;;; ---- 10-17: boolean --------------------------------------------------------------------

(defc60 bx (set-x i (xr j)))
(defc60 bxand (set-x i (logand (xr j) (xr k))))
(defc60 bxor (set-x i (logior (xr j) (xr k))))
(defc60 bxxor (set-x i (logxor (xr j) (xr k))))
(defc60 bxnot (set-x i (logxor (xr k) +m60+)))
(defc60 bxandn (set-x i (logand (xr j) (logxor (xr k) +m60+))))
(defc60 bxorn (set-x i (logior (xr j) (logxor (xr k) +m60+))))
(defc60 bxxorn (set-x i (logxor (xr j) (logxor (xr k) +m60+))))

;;; ---- 20-27, 43: shifts, normalize, pack, mask -------------------------------------------

;; a left circular shift of 60 bits by N (0 to 63: 60-63 as 0-3)
(defmacro lcirc (v n)
  (let ((c (gensym "N")))
    `(let ((,c (if (>= ,n 60) (- ,n 60) ,n)))
       (rotl 60 ,v ,c))))

;; a right shift with sign extension by N (0 to 63: past 60 as 60)
(defmacro rarith (v n) `(wrap 60 (ash (sext 60 ,v) (- (min ,n 60)))))

;; 4-16: LXi jk left circular; AXi jk right with sign extension
(defc60 lx (set-x i (lcirc (xr i) jk)))
(defc60 ax (set-x i (rarith (xr i) jk)))

;; 4-16, 4-17: LXi Bj Xk: Bj positive, left circular by its low 6 bits;
;; negative, right with sign extension by its complement's low 11 bits, +0
;; past 63. AXi Bj Xk the reverse
(defc60 lxb
  (let ((n (br j)))
    (if (= (bit-at n 17) 0)
        (set-x i (lcirc (xr k) (wrap 6 n)))
        (let ((c (wrap 11 (logxor n (ones 18)))))
          (set-x i (if (> c 63) 0 (rarith (xr k) c)))))))
(defc60 axb
  (let ((n (br j)))
    (if (= (bit-at n 17) 0)
        (let ((c (wrap 11 n)))
          (set-x i (if (> c 63) 0 (rarith (xr k) c))))
        (set-x i (lcirc (xr k) (wrap 6 (logxor n (ones 18))))))))

;; 4-18: NXi Bj Xk normalize, ZXi round normalize: the shift count to Bj
(defmacro normalize (round)
  `(let ((fl (float-flags (xr k))))
     (multiple-value-bind (r n) (cdc60-normalize (xr k) ,round)
       (set-x i r)
       (set-b j n))
     (float-exit fl)))
(defc60 nx (normalize 0))
(defc60 zx (normalize 1))

;; 4-19: UXi Bj Xk unpack, PXi Bj Xk pack
(defc60 ux
  (multiple-value-bind (c e) (cdc60-unpack (xr k))
    (set-x i c)
    (set-b j e)))
(defc60 px (set-x i (cdc60-pack (xr k) (br j))))

;; 4-25: MXi jk: a mask of jk ones from bit 59 (past 60 as 60)
(defc60 mx
  (let ((n (min jk 60)))
    (set-x i (ash (- (ash 1 n) 1) (- 60 n)))))

;;; ---- 30-35, 40-45: floating point ------------------------------------------------------

;; the operands' and the result's exit conditions, then the error exit
;; ([C170HR] 4-20 to 4-26; [DTCYBER] cpOp30 ... cpOp45)
(defmacro float-op (form)
  `(let* ((f1 (float-flags (xr j))) (f2 (float-flags (xr k))) (r ,form) (f3 (float-flags r)))
     (set-x i r)
     (float-exit (logior f1 f2 f3))))

(defmacro f175 () `(feature-case (:f175 1) (t 0)))
(defmacro neg-k () `(logxor (xr k) +m60+))

(defc60 fx (float-op (cdc60-fadd (xr j) (xr k) 0 0 (f175))))
(defc60 fxs (float-op (cdc60-fadd (xr j) (neg-k) 0 0 (f175))))
(defc60 dx (float-op (cdc60-fadd (xr j) (xr k) 0 1 (f175))))
(defc60 dxs (float-op (cdc60-fadd (xr j) (neg-k) 0 1 (f175))))
(defc60 rx (float-op (cdc60-fadd (xr j) (xr k) 1 0 (f175))))
(defc60 rxs (float-op (cdc60-fadd (xr j) (neg-k) 1 0 (f175))))
(defc60 fm (float-op (cdc60-fmul (xr j) (xr k) 0 0 (f175))))
(defc60 rm (float-op (cdc60-fmul (xr j) (xr k) 1 0 (f175))))
(defc60 dm (float-op (cdc60-fmul (xr j) (xr k) 0 1 (f175))))
(defc60 fd (float-op (cdc60-fdiv (xr j) (xr k) 0)))
(defc60 rd (float-op (cdc60-fdiv (xr j) (xr k) 1)))

;; 4-21, 4-22: IXi Xj+Xk and Xj-Xk, one's complement in 60 bits
(defc60 ix (set-x i (oc-add 60 (xr j) (xr k))))
(defc60 ixs (set-x i (oc-sub 60 (xr j) (xr k))))

;;; ---- 46, 47: pass, the CMU, count -----------------------------------------------------

(defc60 no nil)
(defc60 nocmu (error-exit))

;; 4-27: CXi Xk, the ones of Xk
(defc60 cx (set-x i (logcount (xr k))))

;; the CMU ([C170HR] 4-26, 4-27; [DTCYBER] cpuCmuMoveIndirect ...): a
;; descriptor of K1 (bits 47-30), C1 (25-22), K2 (17-0), C2 (21-18) and
;; a length LL (bits 29-26, and above them bits 50-48, or 56-48 for IM's);
;; characters are 6 bits, C 0 the word's upper one. A C past 9 is an
;; address condition (the instruction then a pass); an address out of
;; range ends the instruction where it is. X0 gets 0 (moves) or the
;; compare's result; then the next word
(defmacro cmu-ok (r) `(and (in-range-p ,r) (< (cm-abs ,r) (cdc60-cmwords cpu))))
(defmacro cmu-char (r c) `(ldb (byte 6 (* 6 (- 9 ,c))) (cm-word (cm-abs ,r))))

(defmacro cmu-loop (desc lbits mode)
  "MODE :move, :uncollated or :collated over descriptor DESC (the length's high field LBITS bits)"
  `(let* ((dsc ,desc)
          (k1 (ldb (byte 18 30) dsc)) (k2 (ldb (byte 18 0) dsc))
          (c1 (ldb (byte 4 22) dsc)) (c2 (ldb (byte 4 18) dsc))
          (ll (logior (ldb (byte 4 26) dsc) (ash (ldb (byte ,lbits 48) dsc) 4)))
          (res 0) (going 1))
     (when (or (> c1 9) (> c2 9)
               ,@(when (eq mode :collated) '((not (cmu-ok (ar 0))))))
       (setq ll 0)
       (exit-condition +exit-address+))
     (loop
       (when (or (= ll 0) (= going 0)) (return))
       (setq ll (- ll 1))
       (if (not (and (cmu-ok k1) (cmu-ok k2)))
           (progn (setq going 0) (exit-condition +exit-address+))
           (let ((b1 (cmu-char k1 c1)) (b2 (cmu-char k2 c2)))
             ,(if (eq mode :move)
                  `(let ((l (cm-abs k2)))
                     (cm-store l (dpb b1 (byte 6 (* 6 (- 9 c2))) (cm-word l))))
                  `(when (/= b1 b2)
                     ,@(when (eq mode :collated)
                         '((setq b1 (cmu-char (add18 (ar 0) (ash b1 -3)) (logand b1 7))
                                 b2 (cmu-char (add18 (ar 0) (ash b2 -3)) (logand b2 7)))))
                     (when (/= b1 b2)
                       (setq res (if (< b1 b2) (logxor (+ ll 1) +m60+) (+ ll 1)) going 0))))
             (setq c1 (+ c1 1) c2 (+ c2 1))
             (when (> c1 9) (setq c1 0 k1 (wrap 18 (+ k1 1))))
             (when (> c2 9) (setq c2 0 k2 (wrap 18 (+ k2 1)))))))
     (set-x 0 res)
     (jump (+ (p-word) 1))))

(defmacro cmu-upper-only ()
  `(when (/= (logand (insn-pc) 3) 0) (error-exit)))

(defc60 im
  (cmu-upper-only)
  (let ((d (add18 (br j) q)))
    (if (not (in-range-p d))
        (exit-condition +exit-address+)
        (cmu-loop (cm-word (cm-abs d)) 9 :move))))
(defc60 dmv (cmu-upper-only) (cmu-loop (cdc60-word cpu) 3 :move))
(defc60 cc (cmu-upper-only) (cmu-loop (cdc60-word cpu) 3 :collated))
(defc60 cu (cmu-upper-only) (cmu-loop (cdc60-word cpu) 3 :uncollated))

;;; ---- 50-77: increment ------------------------------------------------------------------

;; 4-23 to 4-25: SAi, SBi, SXi of Aj + K, Bj + K, Xj + K (Xj's low 18 bits),
;; Xj + Bk, Aj + Bk, Aj - Bk, Bj + Bk, Bj - Bk in the 18-bit adder; SA's
;; side effect on X (A-EFFECT); SX's result sign-extended to 60 bits
(defmacro defincr (prefix template)
  "the eight forms of PREFIX, TEMPLATE's $V the sum"
  (flet ((n (s) (intern (concatenate 'string (symbol-name prefix) "-" s) :isa.cdc60))
         (fill-in (v) (subst v '$v template)))
    `(progn
       (defc60 ,(n "AK") ,(fill-in '(add18 (ar j) q)))
       (defc60 ,(n "BK") ,(fill-in '(add18 (br j) q)))
       (defc60 ,(n "XK") ,(fill-in '(add18 (wrap 18 (xr j)) q)))
       (defc60 ,(n "XB") ,(fill-in '(add18 (wrap 18 (xr j)) (br k))))
       (defc60 ,(n "AB") ,(fill-in '(add18 (ar j) (br k))))
       (defc60 ,(n "AMB") ,(fill-in '(sub18 (ar j) (br k))))
       (defc60 ,(n "BB") ,(fill-in '(add18 (br j) (br k))))
       (defc60 ,(n "BMB") ,(fill-in '(sub18 (br j) (br k)))))))

(defincr sa (progn (set-a i $v) (a-effect i)))
(defincr sb (set-b i $v))
(defincr sx (set-x i (sx60 $v)))
