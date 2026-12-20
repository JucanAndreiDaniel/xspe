;;;; kerngfx9.lisp - ctil's GCN 5.1 / Vega (gfx90c, wave64) compute kernel compiler engine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Separate stage 2->3 engine sharing tools/ctil/src/kernbase.lisp with kernplan.lisp so
;;;; src/isa/rdna/model/gfx90c.lisp (wave64, [VEGAISA]) compiles alongside the RDNA2 wave32
;;;; model in kernplan with zero runtime target branching and zero C symbol collision
;;;; (engine KERNGFX9, --prefix krng9).

(in-package :isel)

;;; ---- Declarative compute target table ----------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *kern-targets*
    '(;; (id backend-name max-push-params required-p)
      (0 "amdgpu_gfx9" 8 0))
    "Proved core:grv -> GCN 5.1 / Vega GFX9 wave64 compute target exposed by kerngfx9."))

;;; ---- Engine entries ----------------------------------------------------------------------------

(defmacro krng9-entry (name c-name lambda-list &body body)
  "Define a kerngfx9 engine entry lowered by ctil stage 2->3 as krng9_<c-name>."
  `(define-engine-entry kerngfx9 ,name ,c-name ,lambda-list ,@body))

(define-kern-graph-entries kerngfx9)

(krng9-entry kern-reset "reset" ()
  "Reset core:grv + gfx90c grvrdna state and initialize memory state0 for bindings 0..15."
  (krnp-reset-base)
  (setq *grvrdna-why* 0
        *grvrdna-why-kind* 0)
  0)

(krng9-entry kern-compile-target "compile_target" (tid ban-srem wg-default)
  "Root dirty binding states and compile graph for GFX9 wave64 target TID -> u32 blob word count or 0."
  (declare (type u32 tid ban-srem wg-default) (ignore ban-srem wg-default))
  (when (= (krnp-prepare-compile tid) 0)
    (return-from kern-compile-target 0))
  (case tid
    ;; 0: "amdgpu_gfx9" — raw GFX9 / Vega wave64 (2-word header: 'GFX9', vgprs | (sgprs << 16))
    (0
     (let ((n (grvrdna-compile)))
       (declare (type u32 n))
       (setf (krnp-g last-why) *grvrdna-why*
             (krnp-g last-why-kind) *grvrdna-why-kind*)
       (when (and (> n 0) (= *grvrdna-why* 0))
         (setf (krnp-g last-nhdr) 2
               (krnp-g last-hdr0) #x47465839
               (krnp-g last-hdr1) (logior (logand *grvrdna-vgprs* #xFFFF)
                                          (ash (logand *grvrdna-sgprs* #xFFFF) 16))
               (krnp-g last-nwords) (+ n 2))
         (return-from kern-compile-target (+ n 2)))
       0))
    (otherwise
     (setf (krnp-g last-why) +krnp-why-api+
           (krnp-g last-why-kind) tid)
     0)))

(krng9-entry kern-word "word" (idx)
  "32-bit word IDX (0 .. KERN-WORD-COUNT - 1) of the last compiled GFX9 target blob."
  (declare (type u32 idx))
  (let ((tot (krnp-g last-nwords))
        (nhdr (krnp-g last-nhdr)))
    (declare (type u32 tot nhdr))
    (when (>= idx tot)
      (return-from kern-word 0))
    (when (< idx nhdr)
      (return-from kern-word (if (= idx 0) (krnp-g last-hdr0) (krnp-g last-hdr1))))
    (let ((off (- idx nhdr)))
      (declare (type u32 off))
      (the u32
           (if (= (krnp-g last-target) 0)
               (aref *rd-code* off)
               0)))))

#+ctil (%engine 'kerngfx9)
