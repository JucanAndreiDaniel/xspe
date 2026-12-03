;;;; spux86l.lisp - SPU -> x86-64: the SPU's lane maps covered lane by lane with xmm forms.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The pair front-end of the SPU (src/isa/spu) as a guest and x86-64 as a
;;;; host, over the generic matcher and the x86 host layer's lanes
;;;; (x86vec.lisp). An SPU register is an xmm register, its 128 bits as they
;;;; are (big-endian lane 0, the preferred slot, in bits 127:96), so a lane
;;;; map of any width is the same lane map on the xmm register:
;;;;
;;;;  - SPU-X86-LANES reads what an instruction writes as a map of W-bit
;;;;    lanes (a VMAP, or a whole-register logic form over registers and
;;;;    splats), each splat of a value known at translation a constant lane;
;;;;    an instruction that writes anything else (the FPSCR besides its
;;;;    register, a store, the npc) is not one;
;;;;  - an instruction whose value is known at translation (il, ila, fsmbi)
;;;;    is a constant vector;
;;;;  - SPU-X86-TILINGS covers each lane body with the lane tiles of its
;;;;    width, cheapest first (the build's cost model), the core identities
;;;;    of X86-LANE-ALTERNATIVES tried as other spellings;
;;;;  - PROVE-SPU-X86 proves every covering by SAT, lane against lane, for
;;;;    every value of the lanes and of the instruction's fields.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(spu-x86-lanes spu-x86-lane-tilings print-spu-x86-lane-tilings prove-spu-x86-lanes print-spu-x86-lane-proofs))

  (defun spu-x86-lane-fields (insn)
    "INSN's fields as ((name . width) ...)"
    (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn)))

  (defun spu-x86-lane-value (insn)
    "the value INSN writes to its one register, when that is all it writes
     (its LETs, which bind registers and fields, put in)"
    (labels ((flat (f)
               (cond ((and (consp f) (eq (car f) 'progn)) (mapcan #'flat (cdr f)))
                     ((and (consp f) (member (car f) '(let let*)) (every #'consp (second f)))
                      (let ((forms (cddr f)))
                        (dolist (b (reverse (second f)))
                          (setq forms (subst (second b) (first b) forms)))
                        (mapcan #'flat forms)))
                     (t (list f)))))
      (lane-write (mapcan #'flat (insn-canon insn)))))

  (defun spu-splat-lane (x w)
    "the lane of width W of (vsplat k v), X, with V known at translation:
     the k-bit value repeated (k <= w); nil for anything else"
    (when (and (consp x) (eq (car x) 'vsplat) (integerp (second x)) (<= (second x) w)
               (= (mod w (second x)) 0) (static-p (third x)))
      (let ((k (second x)) (m 0))
        (dotimes (j (floor w k)) (setq m (logior m (ash 1 (* j k)))))
        (if (= m 1) `(wrap ,w ,(third x)) `(* (wrap ,k ,(third x)) ,m)))))

  (defun spu-logic-lanes (form)
    "a whole-register logic form over registers and splats as (vmap 32 ...),
     the splats as constant lanes; or nil"
    (let ((vars nil) (args nil) (n 0))
      (labels ((lanes (x)
                 (cond ((and (consp x) (eq (car x) :reg))
                        (let ((seen (position x args :test #'equal)))
                          (if seen
                              (nth seen vars)
                              (let ((v (intern (format nil "L~D" n) :isel)))
                                (incf n) (push v vars) (push x args) v))))
                       ((spu-splat-lane x 32))
                       ((and (consp x) (member (car x) '(logand logior logxor)))
                        (let ((parts (mapcar #'lanes (cdr x))))
                          (and (every #'identity parts) (cons (car x) parts))))
                       ((and (consp x) (eq (car x) 'wrap) (eql (second x) 128)
                             (consp (third x)) (eq (car (third x)) 'lognot))
                        (let ((y (lanes (second (third x)))))
                          (and y `(wrap 32 (lognot ,y)))))
                       (t nil))))
        (let ((body (and (consp form) (member (car form) '(logand logior logxor wrap)) (lanes form))))
          (and body vars `(vmap 32 (lambda ,(reverse vars) ,body) ,@(reverse args)))))))

  (defun spu-x86-lanes (insn)
    "-> :lanes, the width, the lane variables, the lane body and the
     registers they stand for, when INSN writes one register with a map of
     lanes; :constant and the value when that value is known at
     translation; nil otherwise"
    (let* ((*field-widths* (spu-x86-lane-fields insn))
           (value (spu-x86-lane-value insn)))
      (cond ((null value) nil)
            ((static-p value) (values :constant nil nil value nil))
            (t
             (let ((parts (vmap-parts (or (spu-logic-lanes value) value))))
               (when parts
                 (destructuring-bind (w params body args) parts
                   (let ((vars nil) (regs nil) (subst nil))
                     (loop for p in params for a in args
                           do (cond ((and (consp a) (eq (car a) :reg)) (push p vars) (push a regs))
                                    ((spu-splat-lane a w) (push (cons p (spu-splat-lane a w)) subst))
                                    (t (return-from spu-x86-lanes nil))))
                     (values :lanes w (nreverse vars) (simp (sublis subst body)) (nreverse regs))))))))))

  (defun spu-x86-lane-cover (w params body fields)
    "-> cost and plan of BODY, a lane of width W over the lane variables
     PARAMS, with the lane tiles of that width"
    (with-isel-host ((isel-host :x86-vec))
      (let* ((tiles (x86-vec-width-tiles w))
             (*tile-source* (lambda () tiles))
             (*alternatives* #'x86-lane-alternatives)
             (*x86-lane-leaves* params)
             (*field-widths* fields)
             (*uwidth-leaf* (lambda (x) (and (member x params) w))))
        (cover body (x86-lane-kind w) params (make-hash-table :test 'equal)))))

  (defvar *spu-x86-lane-tilings* nil)

  (defun spu-x86-lane-tilings ()
    "for each SPU instruction: (name class width cost plan params body regs):
     CLASS :lanes (a map of WIDTH-bit lanes; COST and PLAN nil when no
     covering exists), :constant (PLAN the value), :other (not a lane map:
     a quadword shift or shuffle, a load or store, a branch, a channel, a
     float with its status)"
    (or *spu-x86-lane-tilings*
        (setq *spu-x86-lane-tilings*
              (mapcar (lambda (insn)
                        (multiple-value-bind (class w params body regs) (spu-x86-lanes insn)
                          (case class
                            (:lanes
                             (multiple-value-bind (cost plan) (spu-x86-lane-cover w params body (spu-x86-lane-fields insn))
                               (list (insn-name insn) :lanes w cost plan params body regs)))
                            (:constant (list (insn-name insn) :constant 128 0 body nil body nil))
                            (t (list (insn-name insn) :other nil nil nil nil nil nil)))))
                      (isa-insn-list 'isa.spu::spu)))))

  (defun print-spu-x86-lane-tilings ()
    "each covering in SSA, then the counts"
    (let ((ts (spu-x86-lane-tilings)) (*print-pretty* nil))
      (dolist (x ts)
        (destructuring-bind (name class w cost plan params body regs) x
          (declare (ignore body))
          (case class
            (:lanes (if cost
                        (format t "~(~A~) [~D] lanes ~D:~{ ~S~}~%" name cost w
                                (sublis (mapcar #'cons params regs) (plan-ssa plan)))
                        (format t "~(~A~) lanes ~D: not covered~%" name w)))
            (:constant (format t "~(~A~) constant ~S~%" name plan)))))
      (format t "spu -> x86: ~D instructions, ~D lane maps (~D covered), ~D constants, ~D others~%"
              (length ts) (count :lanes ts :key #'second)
              (count-if (lambda (x) (and (eq (second x) :lanes) (fourth x))) ts)
              (count :constant ts :key #'second) (count :other ts :key #'second))
      (format t "lane maps not covered:~{ ~(~A~)~}~%"
              (mapcar #'first (remove-if-not (lambda (x) (and (eq (second x) :lanes) (null (fourth x)))) ts)))
      (format t "others:~{ ~(~A~)~}~%" (mapcar #'first (remove :other ts :key #'second :test-not #'eq))))))
