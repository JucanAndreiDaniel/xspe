;;;; placecal_export.lisp - end-to-end verification that tools/placecal's emitted declarative Lisp
;;;; loads cleanly into core:*cost-models*, core:*bufplan-hosts*, and core:*passplan-hosts*,
;;;; and drives real CPU-vs-GPU placement crossover decisions in passplan-solve / passplan-verify.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defun pc-assert (cond msg &rest args)
  (unless cond
    (error "placecal_export failed: ~?" msg args)))

(defun pc-engine-of (plan op-id)
  (getf (find op-id (getf plan :placement) :key (lambda (x) (getf x :id))) :engine))

;; 1. Verify defcostmodel registration and calibrated CPU micro-op rows
(let ((cm (find-cost-model 'mock-silicon-cpu)))
  (pc-assert cm "mock-silicon-cpu cost model was not registered")
  (dolist (cls '(:alu :imul :idiv :fp-add :fp-mul :fp-fma :simd-fadd :mem-copy))
    (pc-assert (gethash cls (costm-classes cm))
               "mock-silicon-cpu missing calibrated class ~S" cls)))

;; 2. Verify define-buffer-host registration and calibrated transfer rates
(let ((bh (bufplan-host :mock-silicon)))
  (pc-assert bh ":mock-silicon buffer host was not registered")
  (pc-assert (getf bh :rates) ":mock-silicon buffer host missing :rates"))

;; 3. Verify define-pass-host registration and real CPU-vs-GPU placement crossover
(let ((ph (passplan-host :mock-silicon)))
  (pc-assert ph ":mock-silicon passplan host was not registered")
  (pc-assert (eq (getf ph :architecture) :heterogeneous)
             "expected :heterogeneous architecture, got ~S" (getf ph :architecture)))

(let* ((small-op (list (gfx->pass-op :dispatch :id 1 :src :in :dst :out
                                     :full-overwrite t :items 512 :bytes 4096 :label "small")))
       (large-op (list (gfx->pass-op :dispatch :id 1 :src :in :dst :out
                                     :full-overwrite t :items 200000 :bytes 65536 :label "large")))
       (res-op   (list (gfx->pass-op :dispatch :id 1 :src :in :dst :out
                                     :full-overwrite t :items 20000 :bytes 65536 :label "resident")))
       (p-small (passplan-solve :mock-silicon small-op
                                :initial-residency '((:in . :host))
                                :final-residency '((:out . :host))))
       (p-large (passplan-solve :mock-silicon large-op
                                :initial-residency '((:in . :host))
                                :final-residency '((:out . :host))))
       (p-res   (passplan-solve :mock-silicon res-op
                                :initial-residency '((:in . :device))
                                :final-residency '((:out . :device)))))
  (pc-assert (eq (car (passplan-verify small-op p-small)) :ok) "small-op verify failed")
  (pc-assert (eq (car (passplan-verify large-op p-large)) :ok) "large-op verify failed")
  (pc-assert (eq (car (passplan-verify res-op p-res)) :ok) "res-op verify failed")
  (pc-assert (eq (pc-engine-of p-small 1) :cpu)
             "small dispatch (512 items, 4 KiB) must stay on :cpu, got ~S" (pc-engine-of p-small 1))
  (pc-assert (eq (pc-engine-of p-large 1) :gpu)
             "large dispatch (200000 items, 64 KiB) must offload to :gpu, got ~S" (pc-engine-of p-large 1))
  (pc-assert (eq (pc-engine-of p-res 1) :gpu)
             "VRAM-resident dispatch (20000 items) must run on :gpu, got ~S" (pc-engine-of p-res 1))
  (format t "placecal_export OK: small=~(~A~) large=~(~A~) resident=~(~A~)~%"
          (pc-engine-of p-small 1) (pc-engine-of p-large 1) (pc-engine-of p-res 1)))
