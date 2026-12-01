;;;; ppcx86s.lisp - PowerPC -> x86-64: plans synthesised where the covers find none.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For each PPU instruction the tree cover leaves to the interpreter, each
;;;; variant's writes are covered by the tree cover where it can, else by
;;;; tiling over its e-graph (PPU-EG-TILE, ppcx86e.lisp), else by CEGIS
;;;; (SYNTH-PLAN, synth.lisp) over the x86 host layer's tiles (x86.lisp): a
;;;; static choice in the write splits it, each branch synthesised under its
;;;; test, which joins the samples' and the prover's assumption. Each
;;;; candidate is proved against the write's expression in host memory
;;;; terms; the whole variant is then proved against the raw guest semantics
;;;; (PROVE-PPU-VARIANT, ppcx86p.lisp) like every other. The variants of one
;;;; instruction share what was synthesised (*SYNTH-CACHE*), each reuse
;;;; proved again under its own assumptions. The search uses the x86 layer's
;;;; tiles for the search only too (X86-ALL-TILES: carry pairs, implicit
;;;; registers), so its plans may need what the recompiler does not emit
;;;; yet; PPU-X86-SEARCH's, which it emits, never do.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(ppu-synth-variants print-ppu-synth))

  (defun ppu-synth-write (target e assume guards)
    "-> cost and plan of write TARGET (expression E, host memory terms)
     under the field values ASSUME and the tests GUARDS"
    (let* ((w (if (eq (car target) :slot) (third target) 64))
           (fields (mapcar #'car *field-widths*))
           (pins (remove-if-not (lambda (a) (member (car a) fields)) assume)))
      (flet ((pre (tests) `(and ,@guards ,@tests ,@(mapcar (lambda (a) `(= ,(car a) ,(cdr a))) pins))))
        (synth-plan (static-split (simp `(wrap 64 ,e))) w
                    :fields fields :widths *field-widths* :pins pins
                    :cover-fn (lambda (y)
                                (multiple-value-bind (c plan) (cover y :i64 nil (make-hash-table :test 'equal))
                                  (if c (values c plan) (ppu-eg-tile y :i64))))
                    :test-of (lambda (tests)
                               (let ((fn (eval `(function (lambda ,fields (declare (ignorable ,@fields)) ,(pre tests))))))
                                 (lambda (vs) (apply fn vs))))
                    :prove (lambda (x xw plan tests)
                             (let ((host (catch 'unprovable (host-plan-expr plan (isel-host :x86)))))
                               (if (and (consp host) (eq (car host) :unsupported))
                                   host
                                   (prove-same `(wrap ,xw ,x) `(wrap ,xw (wrap 64 ,host))
                                               :fields *field-widths* :slots *ppu-slots* :assume (pre tests)
                                               :isa 'isa.ppc::ppu))))))))

  (defun ppu-synth-variants (insn)
    "INSN's variants (as PPU-X86-SEARCH's), every write covered or synthesised"
    (let ((*field-widths* (ppu-field-widths insn)) (variants nil) (seen nil)
          (*synth-cache* (make-hash-table :test 'equal))
          ;; the search's tiles too: plans the recompiler cannot emit yet
          (*tile-source* (host-entry (isel-host :x86) :search-tiles)))
      (dolist (assume (guest-variant-assumptions insn) (nreverse variants))
        (multiple-value-bind (effects static-guards) (ppu-effects insn assume)
          (unless (or (eq effects :fail) (member effects seen :test #'equal)
                      (assoc :store effects :test #'equal))
            (push effects seen)
            (let ((guards (append (ppu-guards insn assume) static-guards)) (writes nil) (cost 0) (ok t))
              (dolist (e effects)
                (when ok
                  (multiple-value-bind (c plan) (ppu-synth-write (car e) (cdr e) assume guards)
                    (if c
                        (progn (incf cost c) (push (cons (car e) plan) writes))
                        (setq ok nil)))))
              (when ok
                (setq writes (nreverse writes))
                (push (list cost (append guards (mapcan (lambda (w) (plan-static-guards (cdr w))) writes)) writes assume)
                      variants))))))))

  (defun print-ppu-synth (&optional names)
    "for the PPU instructions without a plan (or NAMES, whatever their
     plans), the synthesised variants, each proved against the raw guest
     semantics"
    (x86-tiles)
    (with-ppu-x86
      (let ((tree (and (null names) (ppu-x86-tilings))) (found 0) (proved 0) (*print-pretty* nil))
        (dolist (insn (isa-insn-list 'isa.ppc::ppu))
          (when (if names (member (insn-name insn) names) (null (cdr (assoc (insn-name insn) tree))))
            (multiple-value-bind (vs us) (timed (ppu-synth-variants insn))
              (dolist (v vs)
                (let ((r (car (prove-ppu-variant (insn-name insn) v))))
                  (incf found)
                  (when (eq r :proved) (incf proved))
                  (format t "~(~A~) [~D] ~(~A~)~@[ ~Dms~]~%" (insn-name insn) (first v) r
                          (and (%getenv-safe "KIT_PROVE_TIMES") (round us 1000)))
                  (dolist (w (third v))
                    (format t "  ~S:~{ ~S~}~%" (car w) (or (plan-ssa (cdr w)) (list (cdr w)))))))
              (finish-output))))
        (format t "ppu synthesis: ~D variants, ~D proved~%" found proved)))))
