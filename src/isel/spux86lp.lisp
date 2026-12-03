;;;; spux86lp.lisp - SPU -> x86-64: every lane covering proved equal to the SPU semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A covering of SPU-X86-TILINGS (spux86l.lisp) is proved by SAT twice:
;;;;
;;;;  - the lane: the lane body against the plan's expression (each tile's
;;;;    lane body with its operands read as the tile reads them), for every
;;;;    value of the lane variables (W bits each) and of the instruction's
;;;;    fields;
;;;;  - the register: what the instruction writes to rt, as SYMEXEC finds it
;;;;    from its semantics (not the lane map the cover was given), against
;;;;    the plan applied to every lane of the registers, for every value of
;;;;    the 128-bit registers and the fields. A mistake in reading the
;;;;    instruction as a lane map (SPU-X86-LANES) fails here.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(prove-spu-x86-lanes print-spu-x86-lane-proofs))

  (defun spu-x86-lane-plan-expr (plan w)
    "the expression PLAN computes on one lane of width W"
    (plan-expr plan (x86-vec-width-tiles w) #'x86-vec-operand-value))

  (defun spu-x86-lane-guest-value (insn)
    "what INSN writes to its one register, by symbolic execution of its semantics"
    (let ((w (guest-writes insn (guest-assumptions insn))))
      (and (= (length w) 1) (cdr (first w)))))

  (defun explicit-lanes (x)
    "X with each (vmap w (lambda params body) args...) as the logior of its
     lanes, each the body with the params the args' bit ranges: the
     definition of VMAP (src/core/vec.lisp) without its declarations, which
     the prover does not read"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          ((and (eq (car x) 'vmap) (vmap-parts x))
           (destructuring-bind (w params body args) (vmap-parts x)
             (let ((args (mapcar #'explicit-lanes args)) (body (explicit-lanes body)))
               (cons 'logior
                     (loop for k below (floor 128 w)
                           collect `(ash (wrap ,w ,(sublis (mapcar (lambda (p a) (cons p `(bit-field ,a ,(* w k) ,w)))
                                                                   params args)
                                                           body))
                                         ,(* w k)))))))
          ((and (eq (car x) 'vsplat) (integerp (second x)))
           (let ((w (second x)) (v (explicit-lanes (third x))))
             (cons 'logior (loop for k below (floor 128 w) collect `(ash (wrap ,w ,v) ,(* w k))))))
          (t (cons (car x) (mapcar #'explicit-lanes (cdr x))))))

  (defun prove-spu-x86-lanes ()
    "((name lane-status register-status microseconds) ...) for every lane
     covering and every constant of SPU-X86-TILINGS"
    (loop for (name class w cost plan params body regs) in (spu-x86-lane-tilings)
          when (or (and (eq class :lanes) cost) (eq class :constant))
            collect (multiple-value-bind (r us)
                        (timed
                          (let* ((insn (find-insn 'isa.spu::spu name))
                                 (fields (spu-x86-lane-fields insn))
                                 (guest (spu-x86-lane-guest-value insn)))
                            (if (eq class :constant)
                                (list :constant
                                      (if guest
                                          (car (prove-same (explicit-lanes `(wrap 128 ,guest)) (explicit-lanes `(wrap 128 ,plan))
                                                           :fields fields :reg-width 128 :isa 'isa.spu::spu))
                                          :no-write))
                                (let ((host (catch 'unprovable (spu-x86-lane-plan-expr plan w))))
                                  (if (eq (car host) :unsupported)
                                      (list host host)
                                      (list (car (prove-same `(wrap ,w ,body) `(wrap ,w ,host)
                                                             :fields (append (mapcar (lambda (p) (cons p w)) params) fields)))
                                            (if guest
                                                (car (prove-same (explicit-lanes `(wrap 128 ,guest))
                                                                 (explicit-lanes `(vmap ,w (lambda ,params (wrap ,w ,host)) ,@regs))
                                                                 :fields fields :reg-width 128 :isa 'isa.spu::spu))
                                                :no-write)))))))
                      (list name (first r) (second r) us))))

  (defun print-spu-x86-lane-proofs ()
    "each covering's two proofs (lane, register), then the counts"
    (let ((rows (prove-spu-x86-lanes)) (*print-pretty* nil))
      (dolist (r rows)
        (format t "~(~A~): lane ~(~A~), register ~(~A~)~%" (first r) (second r) (third r)))
      (format t "spu -> x86: ~D coverings, ~D lanes proved, ~D registers proved~%" (length rows)
              (count-if (lambda (r) (member (second r) '(:proved :constant))) rows)
              (count :proved rows :key #'third)))))
