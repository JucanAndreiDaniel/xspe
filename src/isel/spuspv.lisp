;;;; spuspv.lisp - SPU -> SPIR-V: the SPU's lane maps matched and covered by SPIR-V operations.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The pair front-end of the SPU (src/isa/spu) as a guest and SPIR-V
;;;; (src/isa/spirv) as a host, over the generic matcher (match.lisp,
;;;; tile.lisp):
;;;;
;;;;  - a v128 register is a uvec4: an SPU instruction whose semantics is a
;;;;    32-bit lane map (VMAP) is matched lane-wise;
;;;;  - SPU-MATCHES finds one SPIR-V operation with the same meaning;
;;;;  - SPU-TILINGS covers it with several: the SPIR-V host layer's integer
;;;;    tiles (spv.lisp), on uvec4 or bvec4, priced by the GPU cost model;
;;;;  - the lane map is guest.lisp's (LANE-WRITE, LANE-MAP), the FPSCR's
;;;;    writes apart (the GPU does not model the SPU's float status);
;;;;  - every covering is checked against the SPU on random inputs
;;;;    (PRINT-SPU-TILINGS with samples).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(spu-matches print-spu-matches spu-tilings print-spu-tilings))

  (defun fpscr-write-p (form)
    "a write of the SPU's FPSCR (the float instructions' status flags): the
     register (:rf fpscr) as CANON reads it"
    (and (consp form) (eq (car form) 'setf) (consp (second form))
         (eq (car (second form)) :rf) (string= (symbol-name (second (second form))) "FPSCR")))

  (defun spu-lane-map-body (insn)
    "INSN's body canonical, progns flattened, without its FPSCR flag writes:
     a covering here gives the lane values, the status flags of the
     extended-range float instructions (fa, csflt, frest ...) are not
     modelled on the GPU"
    (labels ((flat (f) (if (and (consp f) (eq (car f) 'progn)) (mapcan #'flat (cdr f)) (list f))))
      (remove-if #'fpscr-write-p (mapcan #'flat (insn-canon insn)))))

  (defun spu-lane-map (insn)
    "-> lane variables, lane body and operands of INSN's 32-bit lane map
     (LANE-MAP of its one write, the FPSCR's apart), or nil"
    (let ((v (lane-write (spu-lane-map-body insn))))
      (and v (lane-map v (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))))))

  (defun spu-matches ()
    "for each SPU instruction: (name kind detail): :match with (op operands...),
     :none when no single operation fits, :skip when not a 32-bit lane map"
    (let ((ops (spirv-int-ops)) (out nil))
      (dolist (insn (isa-insn-list 'isa.spu::spu))
        (multiple-value-bind (params body args) (spu-lane-map insn)
          (if (not params)
              (push (list (insn-name insn) :skip nil) out)
              (let* ((subject `(vmap 32 (lambda ,params ,body) ,@args))
                     (hit (loop for (name . pat) in ops
                                for m = (match-vmap pat subject)
                                unless (eq m :fail) return (cons name m))))
                (push (list (insn-name insn) (if hit :match :none) hit) out)))))
      (nreverse out)))

  (defun print-spu-matches ()
    (let ((m (spu-matches)) (*print-pretty* nil))
      (dolist (x m)
        (when (eq (second x) :match)
          (format t "~(~A~) -> ~A~{ ~S~}~%" (first x) (car (third x)) (cdr (third x)))))
      (format t "spu: ~D instructions, ~D 32-bit lane maps, ~D matched to one SPIR-V operation~%"
              (length m) (count-if-not (lambda (x) (eq (second x) :skip)) m)
              (count :match m :key #'second))
      (format t "unmatched lane maps:~{ ~(~A~)~}~%"
              (mapcar #'first (remove :none m :key #'second :test-not #'eq)))))
  (defun spu-tilings ()
    "for each SPU 32-bit lane map: (name cost ssa plan) or (name nil nil nil)"
    (let ((*tile-source* #'spv-int-tiles) (*tile-cost* #'spv-tile-cost) (*leaf-p* nil) (*leaf-cost* nil)
          (*alternatives* nil) (*bind-target* nil) (*uwidth-leaf* nil)
          (out nil))
      (dolist (insn (isa-insn-list 'isa.spu::spu))
        (multiple-value-bind (params body args) (spu-lane-map insn)
          (when params
            (multiple-value-bind (cost plan)
                (cover (explicit-conditions body) :u32 params (make-hash-table :test 'equal))
              (let ((ssa (and cost (plan-ssa plan))))
                ;; lane variables back to the guest operands
                (push (list (insn-name insn) cost
                            (sublis (mapcar #'cons params args) ssa)
                            (and cost (sublis-leaves (mapcar #'cons params args) plan)))
                      out))))))
      (nreverse out)))


  (defvar *op-fns* nil)
  (defun op-fn (op rkind okinds)
    (let ((key (list op rkind okinds)))
      (or (cdr (assoc key *op-fns* :test #'equal))
          (let ((f (eval (list 'function
                               (isa.spirv:spv-sem-lambda op (spv-lane-type rkind)
                                                          :ops (mapcar #'spv-lane-type okinds))))))
            (push (cons key f) *op-fns*)
            f))))

  (defun eval-leaf (x regs fields)
    (cond ((integerp x) (vsplat 32 x))
          ((and (consp x) (eq (car x) :reg)) (cdr (assoc (cdr (assoc (second x) fields)) regs)))
          (t (eval `(let ,(mapcar (lambda (f) (list (car f) (cdr f))) fields) ,x)))))

  (defun eval-plan (plan regs fields)
    (if (eq (car plan) :leaf)
        (eval-leaf (second plan) regs fields)
        (apply (op-fn (second plan) (third plan) (fourth plan))
               (mapcar (lambda (p) (eval-plan p regs fields)) (cddddr plan)))))

  (defun verify-spu (name plan samples)
    "the number of SAMPLES on which PLAN computes what SPU instruction NAME does"
    (let* ((insn (find-insn 'isa.spu::spu name)) (ok 0))
      (dotimes (s samples ok)
        (let* ((fields (mapcar (lambda (f)
                                 (cons (first f)
                                       (let ((nm (symbol-name (first f))))
                                         (cond ((string= nm "RT") 3) ((string= nm "RA") 1)
                                               ((string= nm "RB") 2) ((string= nm "RC") 4)
                                               (t (rnd (third f)))))))
                               (insn-fields insn)))
               (regs (loop for r from 1 to 4 collect (cons r (rnd 128))))
               ;; every other sample, rb = ra: equal operands (compares, carries)
               (regs (if (oddp s)
                         (mapcar (lambda (r) (if (= (car r) 2) (cons 2 (cdr (assoc 1 regs))) r)) regs)
                         regs))
               (cpu (isa.spu:make-spu)))
          (dolist (r regs) (setf (aref (isa.spu:spu-gpr cpu) (car r)) (cdr r)))
          (funcall (insn-fn insn) cpu
                   (apply #'isa-encode 'isa.spu::spu name
                          (loop for f in fields
                                append (list (intern (symbol-name (car f)) :keyword) (cdr f)))))
          (when (= (aref (isa.spu:spu-gpr cpu) 3) (eval-plan plan regs fields))
            (incf ok))))))

  (defun print-spu-tilings (&optional (samples 0))
    "the coverings; with SAMPLES, each is also checked against the SPU on
     that many random inputs"
    (let ((ts (spu-tilings)) (*print-pretty* nil))
      (dolist (x ts)
        (when (second x)
          (format t "~(~A~) [~D]~{ ~S~}~@[ verified ~A~]~%" (first x) (second x) (third x)
                  (and (> samples 0) (format nil "~D/~D" (verify-spu (first x) (fourth x) samples) samples)))))
      (format t "spu: ~D 32-bit lane maps, ~D covered by SPIR-V operations~%"
              (length ts) (count-if #'second ts))
      (format t "not covered:~{ ~(~A~)~}~%" (mapcar #'first (remove-if #'second ts))))))
