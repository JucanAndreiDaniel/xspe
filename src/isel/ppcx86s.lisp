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

  (defun ppu-synth-variants (insn)
    "INSN's variants (as PPU-X86-SEARCH's), every write covered or
     synthesised (its :synth strategy)"
    (cdr (first (ppu-x86-search (list (insn-name insn)) :synth))))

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
