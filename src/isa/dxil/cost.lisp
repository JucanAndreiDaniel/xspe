;;;; cost.lisp - what each DXIL operation costs under the selected GPU model.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Derives each DXIL operation's GPU cost class directly from its DEFDXIL
;;;; semantics (src/core/cost/gpuderive.lisp) plus the :dxil microarch profile
;;;; so the BURS matcher prices DXIL tiles consistently with SPIR-V tiles on
;;;; the same GPU cost model.

(in-package :isa.dxil)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defparameter *dxil-unpriced-class* :idiv
    "Fallback cost class for unpriced DXIL operations.")

  (defgpucostprofile :dxil
    :op-tags ((dxil-space-read . :mem-read) (dxil-cbuf-load . :mem-read) (dxil-input-read . :mem-read)
              (dxil-space-write . :mem-write) (dxil-output-write . :mem-write)
              (dxil-tex-fetch . :tex-fetch)
              (dxil-tex-sample-mip . :tex-sample) (dxil-tex-sample-grad . :tex-sample)
              (dxil-tex-sample-cmp . :tex-sample) (dxil-tex-gather . :tex-sample)
              (dxil-tex-gather-cmp . :tex-sample) (dxil-tex-dims . :tex-sample)
              (dxil-quad-deriv . :sg-deriv)
              (dxil-barrier . :barrier)
              (dxil-discard . :discard)
              (dxil-make-handle . :sysval) (dxil-sysval-vec . :sysval) (dxil-flat-thread-id . :sysval))
    :class-map ((:identity . :free) (:tex-sample . :tex) (:tex-fetch . :load)
                (:sg-deriv . :fadd) (:discard . :cmp) (:sysval . :iadd))
    :wide-classes ((:iadd . :iadd64) (:imul . :imul64) (:shift . :shift64))
    :fallbacks ((:fma . :fmul) (:brev . :bitcnt) (:bfi . :shift) (:bfe . :shift) (:tex . :load))
    :multi-fmul-factor 3)

  (defvar *dxil-sem-class-cache* (make-hash-table :test 'equal)
    "Memoized (name -> (canonical-class . factor)) derived from DEFDXIL semantics.")

  (defun dxil-derive-raw-class (inst)
    "Derive (canonical-class . factor) for DXIL instruction INST from its DEFDXIL semantics."
    (let ((name (dxili-name inst)))
      (or (gethash name *dxil-sem-class-cache*)
          (setf (gethash name *dxil-sem-class-cache*)
                (let ((sem (dxili-sem inst)))
                  (multiple-value-bind (cls fac)
                      (cond
                        ((and sem (dxils-clauses sem))
                         (let ((cl (first (dxils-clauses sem))))
                           (gpu-sem-classify-form (fourth cl) :profile :dxil :width-vars (second cl))))
                        ((and sem (dxils-expander sem))
                         (let* ((n (length (dxils-params sem)))
                                (ts (if (string= name "select")
                                        '(bool i32 i32)
                                        (make-list n :initial-element 'i32))))
                           (gpu-sem-classify-form (funcall (dxils-expander sem) 'i32 ts nil) :profile :dxil)))
                        (t (values nil 1)))
                    (cons cls fac)))))))

  (defun dxil-op-class (op type &optional (model *cost-gpu*))
    "-> GPU cost class for DXIL instruction OP with result TYPE under MODEL, and factor."
    (let ((raw (dxil-derive-raw-class (dxil-find-inst op))))
      (multiple-value-bind (comp width) (dxil-comp type)
        (gpu-resolve-class (car raw) (cdr raw) comp width model :dxil))))

  (defun dxil-op-cost (op type &optional (model *cost-gpu*))
    "-> (values units class) for DXIL instruction OP on TYPE under MODEL."
    (multiple-value-bind (class factor) (dxil-op-class op type model)
      (cond
        ((eq class :free) (values 0 :free))
        ((null model) (values 1000 (or class :default)))
        (t
         (let* ((cls (or class *dxil-unpriced-class*))
                (entry (cost-class-entry model cls)))
           (multiple-value-bind (comp width lanes) (dxil-comp type)
             (let* ((n (or lanes 1))
                    (f64-mul (if (and (eq comp :float) (= width 64))
                                 (or (getf (costm-props (find-cost-model model)) :f64) 1)
                                 1))
                    (base (if entry (cost-units entry) 1000)))
               (values (* base (or factor 1) n f64-mul) cls))))))))

  (defun dxil-op-cost-units (op type &optional (model *cost-gpu*))
    "Integer cost units of DXIL instruction OP on TYPE under MODEL."
    (nth-value 0 (dxil-op-cost op type model))))
