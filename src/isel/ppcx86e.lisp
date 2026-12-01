;;;; ppcx86e.lisp - PowerPC -> x86-64: plans tiled over e-graph classes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The same search as PPU-X86-SEARCH (ppcx86.lisp), each write covered by
;;;; EG-COVER (egraph.lisp) instead of the tree cover: the write's
;;;; expression (the tree cover's spelling, static choices lifted, and the
;;;; raw one, in one class) is saturated with the axioms, seeded with the
;;;; pair's spellings, then tiled over its classes. So a covering whose
;;;; guest spelling differs from the host's is found when the axioms connect
;;;; the two. PPU-EG-COMPARE checks it against the tree cover's plans: the
;;;; same coverings at equal or lower cost, and the new ones; every plan
;;;; is then proved like the others (ppcx86p.lisp).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(ppu-eg-search ppu-eg-tile print-ppu-eg-compare *ppu-eg-rounds* *ppu-eg-limit*))

  (defvar *ppu-eg-rounds* 4 "saturation rounds per write")
  (defvar *ppu-eg-limit* 1500 "nodes per write's e-graph")

  (defun ppu-eg-tile (x kind &optional also)
    "-> cost and plan of expression X as an operand of KIND (:i64, or
     :effect for a store), tiled over its e-graph: saturated with the
     axioms, seeded with the pair's spellings. ALSO: another spelling of X,
     put in its class first"
    (let* ((g (eg-new :fields *field-widths*)) (root (eg-add g x)))
      (when also (eg-union g root (eg-add g also)))
      (eg-saturate g :rounds *ppu-eg-rounds* :limit *ppu-eg-limit*)
      (eg-seed g kind)
      (eg-cover g root kind (make-hash-table :test 'equal))))

  (defun ppu-eg-cover (target e)
    "-> cost and plan of write TARGET (as PPU-EFFECTS names it) of guest
     expression E, tiled over its e-graph (the tree cover's spelling, static
     choices lifted, and the raw one, in one class)"
    (let ((store (eq (car target) :store)))
      (ppu-eg-tile (static-split (simp (if store e `(wrap 64 ,e)))) (if store :effect :i64)
                   (and (not store) `(wrap 64 ,e)))))

  (defun ppu-eg-variants (insn)
    "INSN's variants as PPU-X86-SEARCH makes them, each write tiled by
     PPU-EG-COVER"
    (let ((*field-widths* (ppu-field-widths insn)) (variants nil) (seen nil))
      (dolist (assume (guest-variant-assumptions insn) (nreverse variants))
        (multiple-value-bind (effects static-guards) (ppu-effects insn assume)
          (unless (or (eq effects :fail) (member effects seen :test #'equal))
            (push effects seen)
            (let ((writes nil) (cost 0) (ok t))
              (dolist (e effects)
                (when ok
                  (multiple-value-bind (c plan) (ppu-eg-cover (car e) (cdr e))
                    (if c
                        (progn (incf cost c) (push (cons (car e) plan) writes))
                        (setq ok nil)))))
              (when ok
                (setq writes (nreverse writes))
                (push (list cost
                            (append (ppu-guards insn assume) static-guards
                                    (mapcan (lambda (w) (plan-static-guards (cdr w))) writes))
                            writes assume)
                      variants))))))))

  (defun ppu-eg-search (&optional names)
    "PPU-X86-SEARCH's result with every write tiled over its e-graph (for
     the instructions NAMES, or all)"
    (with-ppu-x86
      (loop for insn in (isa-insn-list 'isa.ppc::ppu)
            when (or (null names) (member (insn-name insn) names))
              collect (cons (insn-name insn) (ppu-eg-variants insn)))))

  (defun print-ppu-eg-compare (&optional names)
    "for each instruction (of NAMES, or all), the e-graph's variants against
     the tree cover's: same cost, cheaper, dearer, new (no tree cover) or
     lost (no e-graph cover), each new or cheaper one proved"
    (let ((tree (if (and names (null *ppu-x86-tilings*)) (ppu-x86-search names) (ppu-x86-tilings)))
          (same 0) (better nil) (worse nil) (new nil) (lost nil) (*print-pretty* nil))
      (x86-tiles)
      (multiple-value-bind (eg us) (timed (ppu-eg-search names))
        (dolist (x eg)
          (let ((old (cdr (assoc (car x) tree))))
            (dolist (v (cdr x))
              (let ((o (find (fourth v) old :key #'fourth :test #'equal)))
                (cond ((null o) (push (list (car x) v) new))
                      ((= (first v) (first o)) (incf same))
                      ((< (first v) (first o)) (push (list (car x) v (first o)) better))
                      (t (push (list (car x) v (first o)) worse)))))
            (dolist (o old)
              (unless (find (fourth o) (cdr x) :key #'fourth :test #'equal)
                (push (list (car x) o) lost)))))
        (flet ((proof (name v) (car (prove-ppu-variant name v))))
          (dolist (b (reverse better))
            (format t "cheaper: ~(~A~) ~D < ~D, ~(~A~)~%" (first b) (first (second b)) (third b) (proof (first b) (second b))))
          (dolist (b (reverse new))
            (format t "new: ~(~A~) [~D] ~(~A~)~%" (first b) (first (second b)) (proof (first b) (second b)))
            (dolist (w (third (second b)))
              (format t "  ~S:~{ ~S~}~%" (car w) (or (plan-ssa (cdr w)) (list (cdr w))))))
          (dolist (b (reverse worse))
            (format t "dearer: ~(~A~) ~D > ~D~%" (first b) (first (second b)) (third b)))
          (dolist (b (reverse lost))
            (format t "lost: ~(~A~) [~D]~%" (first b) (first (second b)))))
        (format t "ppu e-graph tiling: ~D variants as cheap as the tree cover's, ~D cheaper, ~D new, ~D dearer, ~D lost~@[, ~D ms~]~%"
                same (length better) (length new) (length worse) (length lost)
                (and (%getenv-safe "KIT_PROVE_TIMES") (round us 1000)))))))
