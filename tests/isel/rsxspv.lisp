;;;; rsxspv.lisp - RSX programs -> SPIR-V: the plans, the tiles' normal forms, every covering verified (isel_rsxspv).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defparameter *specials*
  (list #x00000000 #x80000000 #x3F800000 #xBF800000 #x7F800000 #xFF800000 #x7FC00000 #x00000001 #x80400000
        #x3F000000 #x40490FDB #xC2C80000 #x4B000001 #x3EAAAAAB)
  "zeros, ones, infinities, a NaN, denormals, 0.5, pi, -100, 2^23 + 1, 1/3")

(defun sample (k)
  "the K-th sample float (bits): the specials, then pseudo-random finite floats of moderate size"
  (if (< k (length *specials*))
      (nth k *specials*)
      (let ((e (+ 100 (rnd 5))) (m (rnd 23)) (s (rnd 1)))
        (logior (ash s 31) (ash (+ e 10) 23) m))))

(defun same-float (a b)
  "the same value: equal bits, or both NaNs"
  (or (= a b)
      (and (= (ldb (byte 8 23) a) 255) (/= (ldb (byte 23 0) a) 0)
           (= (ldb (byte 8 23) b) 255) (/= (ldb (byte 23 0) b) 0))))

(defun eval-body (params values body)
  (eval `(let ,(mapcar #'list params values) (declare (ignorable ,@params)) ,body)))

(defun scalar-type (k) (if (eq k :bool) 'isa.spirv::bool 'isa.spirv::f32))

;;; 1. the plans
(print-rsxspv-plans)

;;; 2. each tile's body as the matcher sees it is the SPIR-V semantics (under the pair's float
;;;    environment, precision allowances taken as exact) on every sample
(let ((tiles 0) (failed nil))
  (dolist (tile (rsxspv-tiles))
    (let* ((op (getf tile :op)) (params (getf tile :params)) (body (getf tile :body))
           (sem (eval `(function ,(isa.spirv:spv-sem-lambda op (scalar-type (getf tile :rkind))
                                                             :ops (mapcar #'scalar-type (getf tile :okinds))
                                                             :fenv *rsxspv-fenv*))))
           (ok t))
      (incf tiles)
      (dotimes (s 60)
        (let ((args (loop for k in (getf tile :okinds) for i from 0
                          collect (if (eq k :bool) (rnd 1) (sample (if (< s 14) (mod (+ s (* 5 i)) 14) (+ 14 s)))))))
          (unless (same-float (apply sem args) (eval-body params args body))
            (setq ok nil))))
      (unless ok (push op failed))))
  (format t "tiles: ~D, their normal forms agree with the SPIR-V semantics~@[ except ~S~]~%" tiles failed))

;;; 3. every covering computes what the RSX operation does, lane by lane, on the samples
(defun plan-value (ssa sources values)
  "the plan's value: each step's SPIR-V semantics on its arguments"
  (let ((env nil))
    (labels ((arg (a) (cond ((integerp a) a)
                            ((assoc a env) (cdr (assoc a env)))
                            (t (nth (position a (mapcar #'car sources)) values)))))
      (if (eq (car (first ssa)) :leaf)
          (arg (second (first ssa)))
          (progn
            (dolist (step ssa)
              (destructuring-bind (var op &rest args) step
                (let* ((cmp (and (stringp op) (search "OpF" op) (search "rd" op)))
                       (sel (equal op "OpSelect"))
                       (fn (eval `(function ,(isa.spirv:spv-sem-lambda
                                              op (if cmp 'isa.spirv::bool 'isa.spirv::f32)
                                              :ops (cond (cmp '(isa.spirv::f32 isa.spirv::f32))
                                                         (sel '(isa.spirv::bool isa.spirv::f32 isa.spirv::f32))
                                                         (t (make-list (length args) :initial-element 'isa.spirv::f32)))
                                              :fenv *rsxspv-fenv*)))))
                  (push (cons var (apply fn (mapcar #'arg args))) env))))
            (cdr (first env)))))))

(defun guest-lane (insn)
  "-> params and the lane body of the RSX operation's semantics, as written (a constant written
   to every component: no params, the constant's bits)"
  (let* ((form (car (insn-body insn))) (w (second form)))
    (if (and (consp w) (string= (symbol-name (car w)) "VEC4-SPLAT"))
        (values nil (eval (second w)))
        (let* ((v (canon (expand-fmap w))) (parts (vmap-parts v)))
          (values (second parts) (third parts))))))

(let ((covered 0) (verified 0) (bad nil))
  (dolist (p (rsxspv-plans))
    (destructuring-bind (isa name cost ssa sources) p
      (when cost
        (incf covered)
        (multiple-value-bind (params body) (guest-lane (find-insn isa name))
          (let ((ok t))
            (dotimes (s 80)
              (let ((values (loop for i below (length params)
                                  collect (sample (if (< s 28) (mod (+ s (* 3 i)) 14) (+ 14 s i))))))
                (unless (same-float (eval-body params values body) (plan-value ssa sources values))
                  (setq ok nil))))
            (if ok (incf verified) (push name bad)))))))
  (format t "coverings: ~D, verified on 80 samples each: ~D~@[; wrong: ~(~S~)~]~%" covered verified bad))
