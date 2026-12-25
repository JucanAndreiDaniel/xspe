;;;; cost.lisp - Cost classes and pricing for AIR shader operations.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Derives every AIR operation's GPU cost class from its DEFAIR semantics
;;;; (src/core/cost/gpuderive.lisp) plus the :air microarch profile, scaling by
;;;; component count and f64 / f16 rates when the model prices them.

(in-package :isa.air)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defparameter *air-unpriced-class* :idiv
    "Fallback cost class for operations with no measured entry.")

  (defgpucostprofile :air
    :class-map ((:identity . :bitcast))
    :half-classes ((:fadd . :hadd) (:fmul . :hmul) (:fma . :hfma))
    :fallbacks ((:fma . :fmul) (:brev . :bitcnt) (:mulhi . :imul)
                (:simdgroup-barrier . :barrier)))

  (defvar *air-sem-class-cache* (make-hash-table :test 'equal)
    "Memoized (name -> (canonical-class . factor)) derived from DEFAIR semantics.")

  (defun air-derive-raw-class (o)
    "Derive (canonical-class . factor) for AIR op O from its DEFAIR semantics."
    (let ((name (airo-name o)))
      (or (gethash name *air-sem-class-cache*)
          (setf (gethash name *air-sem-class-cache*)
                (let ((sem (airo-sem o))
                      (kind (airo-kind o)))
                  (multiple-value-bind (cls fac)
                      (cond
                        ((eq kind :barrier)
                         (values (if (search "simdgroup" name) :simdgroup-barrier :barrier) 1))
                        ((and sem (airs-clauses sem))
                         (let* ((cl (first (airs-clauses sem)))
                                (vars (second cl))
                                (body (cddr cl))
                                (body (if (eq (car body) :require) (cddr body) body)))
                           (gpu-sem-classify-form (if (cdr body) (cons 'progn body) (car body))
                                                  :profile :air :width-vars vars)))
                        ((and sem (airs-expander sem))
                         (let* ((vals (airs-params sem))
                                (n (length vals))
                                (rt (case kind ((:select :cast) 'i32) (:intr 'f32) (t 'v4f32)))
                                (ts (case kind
                                      (:select '(bool i32 i32))
                                      (:cast '(f32))
                                      (:intr (make-list n :initial-element 'v4f32))
                                      (t (make-list n :initial-element 'v4f32)))))
                           (gpu-sem-classify-form (funcall (airs-expander sem) vals rt ts nil)
                                                  :profile :air)))
                        (t (values nil 1)))
                    (cons cls fac)))))))

  (defun air-op-class (op type &optional (model *cost-gpu*))
    "-> ucas cost class for AIR OP with result TYPE under MODEL, and factor."
    (let* ((o (air-find-op op))
           (raw (air-derive-raw-class o)))
      (multiple-value-bind (comp width) (air-comp type)
        (gpu-resolve-class (car raw) (cdr raw) comp width model :air))))

  (defun air-op-cost (op type &key const (model *cost-gpu*))
    "-> cost-entry of AIR OP producing TYPE under MODEL, its class, and source (:ucas/:unpriced)."
    (multiple-value-bind (class factor) (air-op-class op type model)
      (multiple-value-bind (comp width n) (air-comp type)
        (gpu-derive-op-cost class factor comp width n model
                            :const const :how :ucas :unpriced-class *air-unpriced-class*))))

  (defun air-op-cost-units (op type &rest keys)
    (cost-units (apply #'air-op-cost op type keys)))

  (defun air-cost-coverage (&optional (model *cost-gpu*))
    "-> priced-ops, total-ops, priced-with-sem, total-with-sem."
    (let ((priced 0) (total 0) (sem-priced 0) (sem 0))
      (dolist (o *air-op-list*)
        (let ((class (air-op-class (airo-name o) 'f32 model)))
          (incf total)
          (when (airo-sem o) (incf sem))
          (when class
            (incf priced)
            (when (airo-sem o) (incf sem-priced)))))
      (values priced total sem-priced sem))))
