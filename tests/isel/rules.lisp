;; Ruler-style SAT-proved rule inference (tools/ctil/src/rules.c, src/isel/rules.lisp)
;; and Piece 2 end-to-end PPU x86-64 selection check (src/isel/search.lisp):
;; 1. Harvest observational-equivalence candidates, filter derivable ones, prove
;;    every accepted rule by SAT (0 unproved), refute bogus rule.
;; 2. Compare Piece 2 (*P2-EGRAPH-FUSE-ENABLED* = T vs NIL) on representative PPU
;;    instructions: 0 lost, 0 dearer, strictly improved, ANDN selected for ANDC (the
;;    e-graph's own extraction of rs & ~rb as ANDN, then the plan's), and every selected
;;    Piece 2 variant proved by SAT (PROVE-PPU-VARIANT).
(in-package :isel)
(setq *print-pretty* nil)

;; 1. Ruler inference + independent SAT re-verification
(multiple-value-bind (rules nc nd np nr)
    (install-inferred-rules :nin 2 :width 16 :max-cost 2 :max-cands 256 :max-rules 24 :bmi1 t)
  (declare (ignore nr))
  (let ((unproved 0))
    (dolist (r rules)
      (let* ((lhs (first r)) (rhs (second r))
             (pw (if (or (feg-pat-has-mul-p lhs) (feg-pat-has-mul-p rhs)) 8 16))
             (nv (let ((m -1))
                   (labels ((scan (x)
                              (cond ((atom x) nil)
                                    ((eq (car x) :pvar) (setq m (max m (second x))))
                                    (t (dolist (y (cdr x)) (scan y))))))
                     (scan lhs) (scan rhs) (1+ m)))))
        (unless (prove-feg-rule lhs rhs nv :width pw)
          (incf unproved))))
    (format t "rules infer: cands > 0 (~A), proved > 0 (~A), derived >= 0 (~A)~%"
            (> nc 0) (> np 0) (>= nd 0))
    (format t "rules re-verify SAT: ~D unproved~%" unproved)
    (format t "rules refute false: ~A~%"
            (null (prove-feg-rule '(:add (:pvar 0) 1) '(:pvar 0) 1 :width 8)))))

;; 2. End-to-end Piece 2 PPU selection vs Piece 1 baseline + SAT proof of every variant
(defun plan-has-op-p (plan sym)
  (cond ((atom plan) nil)
        ((eq (car plan) :leaf) nil)
        ((eq (car plan) :static) (or (plan-has-op-p (third plan) sym) (plan-has-op-p (fourth plan) sym)))
        ((eq (car plan) :op) (or (equal (second plan) sym)
                                 (some (lambda (c) (plan-has-op-p c sym)) (cddddr plan))))
        (t nil)))

(let ((names '(isa.ppc::andc isa.ppc::addic isa.ppc::bclr isa.ppc::addc isa.ppc::subfc)))
  (let* ((p2-ts (let ((*p2-egraph-fuse-enabled* t)) (ppu-x86-search names)))
         (p1-ts (let ((*p2-egraph-fuse-enabled* nil)) (ppu-x86-search names)))
         (lost 0) (dearer 0) (improved 0) (checked 0) (unproved 0)
         (andc-uses-andn nil))
    (loop for p2 in p2-ts for p1 in p1-ts do
      (let ((name (car p2))
            (v2s (cdr p2))
            (v1s (cdr p1)))
        (when (< (length v2s) (length v1s)) (incf lost (- (length v1s) (length v2s))))
        (loop for v2 in v2s for v1 in v1s do
          (incf checked)
          (cond ((> (first v2) (first v1)) (incf dearer))
                ((< (first v2) (first v1)) (incf improved)))
          (when (eq name 'isa.ppc::andc)
            (dolist (w (third v2))
              (when (plan-has-op-p (cdr w) 'isa.x86::andn.r64a.r64b.r/m64)
                (setq andc-uses-andn t))))
          (unless (eq (car (prove-ppu-variant name v2)) :proved)
            (incf unproved)))))
    (format t "p2 ppu sample: checked > 0 (~A), lost ~D, dearer ~D, improved > 0 (~A)~%"
            (> checked 0) lost dearer (> improved 0))
    (let ((best (first (feg-saturate (feg-encode '(logand (:reg isa.ppc::rs) (lognot (:reg isa.ppc::rb))))
                                     :rules *feg-core-rules* :width 64 :rounds 4 :max-nodes 4096
                                     :max-alts 4))))
      (format t "p2 e-graph extracts rs & ~~rb as ANDN: ~A~%" (and (consp best) (eq (car best) :andn))))
    (format t "p2 andc selects ANDN: ~A~%" andc-uses-andn)
    (format t "p2 ppu sample SAT proved: ~D unproved~%" unproved)))
