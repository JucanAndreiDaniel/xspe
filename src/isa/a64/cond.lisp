;;;; cond.lisp - A64 conditional select and conditional compare, written by hand from the stubs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As int.lisp: the Sail of gen/stubs.lisp (a64.sail) in the normalized
;;;; vocabulary, DEFA64W the two widths of a body.

(in-package :isa.a64)

;; ConditionHolds(cond) (Arm ARM J1.1.3): cond<3:1> picks a test of NZCV,
;; cond<0> negates it, except for 1111 (always)
(defmacro condition-holds (cond)
  (let ((c (gensym "C")) (r (gensym "R")))
    `(let* ((,c ,cond)
            (,r (case (ash ,c -1)
                  (0 (reg-field nzcv z))
                  (1 (reg-field nzcv c))
                  (2 (reg-field nzcv n))
                  (3 (reg-field nzcv v))
                  (4 (logand (reg-field nzcv c) (- 1 (reg-field nzcv z))))
                  (5 (b2i (= (reg-field nzcv n) (reg-field nzcv v))))
                  (6 (logand (b2i (= (reg-field nzcv n) (reg-field nzcv v))) (- 1 (reg-field nzcv z))))
                  (t 1))))
       (if (and (= (bit-at ,c 0) 1) (/= ,c 15)) (- 1 ,r) ,r))))

;;; ---- CSEL, CSINC, CSINV, CSNEG ([a64.sail] execute_..._conditional_select) --------
;; Rn where the condition holds, else Rm, inverted (CSINV, CSNEG) and plus
;; one (CSINC, CSNEG); register 31 the zero register (CSET, CINC ... are these)
(defmacro csel-body (w inv inc)
  `(set-x rd ,w (if (= (condition-holds cond) 1)
                    (xreg rn ,w)
                    (let ((m ,(if inv `(wrap ,w (lognot (xreg rm ,w))) `(xreg rm ,w))))
                      ,(if inc `(wrap ,w (+ m 1)) 'm)))))

(defa64w csel (w) (csel-body w nil nil))
(defa64w csinc (w) (csel-body w nil t))
(defa64w csinv (w) (csel-body w t nil))
(defa64w csneg (w) (csel-body w t t))

;;; ---- CCMP, CCMN (register, immediate) ([a64.sail] execute_..._conditional_compare) --
;; where the condition holds, NZCV is AddWithCarry's of Rn and Rm (or imm5),
;; subtracted for CCMP; else the encoding's nzcv
(defmacro ccmp-body (w sub b-form)
  `(if (= (condition-holds cond) 1)
       (let* ((a (xreg rn ,w))
              (m ,b-form)
              (b ,(if sub `(wrap ,w (lognot m)) 'm))
              (cin ,(if sub 1 0))
              (r (wrap ,w (+ a b cin))))
         (set-nzcv-add ,w r a b cin))
       (set-reg nzcv nzcv)))

(defa64w ccmp-reg (w) (ccmp-body w t (xreg rm w)))
(defa64w ccmn-reg (w) (ccmp-body w nil (xreg rm w)))
(defa64w ccmp-imm (w) (ccmp-body w t imm5))
(defa64w ccmn-imm (w) (ccmp-body w nil imm5))
