;;;; kernplan.lisp - ctil's declarative multi-target kernel compiler engine driving core:grv across proved compute ISAs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Replaces the interim fixed-target grvkern path (#2497): one declarative target table (*KERN-TARGETS*) drives
;;;; all proved core:grv -> host compute backends (SPIR-V "vk", RDNA2 "amdgpu", SM89 "d3dkmt_nv", Adreno ir3
;;;; "adreno", and Intel Gen9 EU "i915") behind a single uniform C ABI (engine KERNPLAN, stage 2->3).
;;;; Shared RVSDG graph-building state and entries live in tools/ctil/src/kernbase.lisp.
;;;;
;;;; All engine entries take and return fixed-width integers (<= 64 bits, engine.h):
;;;;   - Memory binding state (bindings 0..15) and pending-load joins are tracked internally in *KRNP* across
;;;;     top-level, gamma (if/else), and theta (loop) regions; dirty bindings' final states are rooted at
;;;;     KERN-COMPILE-TARGET.
;;;;   - KERN-TARGET-COUNT / KERN-TARGET-NAME-BYTE / KERN-TARGET-MAX-PARAMS / KERN-TARGET-REQUIRED advertise the
;;;;     proved compute targets declaratively to tools/btil/src/kern.inc with zero hardcoded backend names or
;;;;     magic numbers in C.
;;;;   - KERN-COMPILE-TARGET compiles the current graph for target TID and exposes the resulting u32 blob
;;;;     (including any 2-word ISA header) through KERN-WORD-COUNT / KERN-WORD / KERN-WHY / KERN-WHY-KIND /
;;;;     KERN-INT64-P.

(in-package :isel)

;;; ---- Declarative compute target table ----------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *kern-targets*
    '(;; (id backend-name max-push-params required-p)
      (0 "vk"        16 1)
      (1 "amdgpu"     8 0)
      (2 "d3dkmt_nv" 16 0)
      (3 "adreno"    16 0)
      (4 "i915"       8 0))
    "Proved core:grv -> host compute targets exposed by kernplan."))

;;; ---- Engine entries ----------------------------------------------------------------------------

(defmacro krnp-entry (name c-name lambda-list &body body)
  "Define a kernplan engine entry lowered by ctil stage 2->3 as krnp_<c-name>."
  `(define-engine-entry kernplan ,name ,c-name ,lambda-list ,@body))

(define-kern-graph-entries kernplan)

(krnp-entry kern-reset "reset" ()
  "Reset core:grv + target backend state and initialize memory state0 for bindings 0..15."
  (krnp-reset-base)
  (setq *grvspv-why* 0
        *grvspv-why-kind* 0
        *gs-words-n* 0
        *gs-ban-srem* 0
        *gs-spec-wg* 1
        *gs-spec-wg-id* 0
        *gs-spec-wg-default* 0
        *grvrdna-why* 0
        *grvrdna-why-kind* 0
        *grvadreno-why* 0
        *grvadreno-why-kind* 0
        *grvi915-why* 0
        *grvi915-why-kind* 0)
  0)

(krnp-entry kern-compile-target "compile_target" (tid ban-srem wg-default)
  "Root dirty binding states and compile graph for target TID -> total u32 blob word count or 0."
  (declare (type u32 tid ban-srem wg-default))
  (when (= (krnp-prepare-compile tid) 0)
    (return-from kern-compile-target 0))
  (case tid
    ;; 0: "vk" — GLCompute SPIR-V with SpecId 0 workgroup size
    (0
     (let ((wg (if (= wg-default 0) 64 wg-default)))
       (declare (type u32 wg))
       (setq *gs-ban-srem* (if (= ban-srem 0) 0 1)
             *gs-spec-wg* 1
             *gs-spec-wg-id* 0
             *gs-spec-wg-default* wg)
       (let ((w (grvspv-compile :ban-srem *gs-ban-srem* :spec-wg 1 :spec-wg-id 0 :wg-x wg)))
         (declare (type u32 w))
         (setf (krnp-g last-why) *grvspv-why*
               (krnp-g last-why-kind) *grvspv-why-kind*
               (krnp-g last-int64) (if (/= *gs-int64* 0) 1 0))
         (when (and (> w 0) (= *grvspv-why* 0))
           (setf (krnp-g last-nwords) w)
           (return-from kern-compile-target w))
         0)))
    ;; 1: "amdgpu" — raw RDNA2 GFX10.3 wave32 (2-word header: 'RDN2', vgprs | (sgprs << 16))
    (1
     (let ((n (grvrdna-compile)))
       (declare (type u32 n))
       (setf (krnp-g last-why) *grvrdna-why*
             (krnp-g last-why-kind) *grvrdna-why-kind*)
       (when (and (> n 0) (= *grvrdna-why* 0))
         (setf (krnp-g last-nhdr) 2
               (krnp-g last-hdr0) #x52444E32
               (krnp-g last-hdr1) (logior (logand *grvrdna-vgprs* #xFFFF)
                                          (ash (logand *grvrdna-sgprs* #xFFFF) 16))
               (krnp-g last-nwords) (+ n 2))
         (return-from kern-compile-target (+ n 2)))
       0))
    ;; 2: "d3dkmt_nv" — raw SM89 Ada SASS (2-word header: 'SM89', gpr-count)
    (2
     (let ((n (grvsm89-compile-static))
           (w (grvsm89-why-code)))
       (declare (type u32 n w))
       (setf (krnp-g last-why) w
             (krnp-g last-why-kind) 0)
       (when (and (> n 0) (= w 0))
         (setf (krnp-g last-nhdr) 2
               (krnp-g last-hdr0) #x534D3839
               (krnp-g last-hdr1) (grvsm89-gpr-count)
               (krnp-g last-nwords) (+ n 2))
         (return-from kern-compile-target (+ n 2)))
       0))
    ;; 3: "adreno" — raw Qualcomm ir3 (2-word header: 'ADR3', footprint | (branchstack << 16))
    (3
     (let ((n (grvadreno-compile)))
       (declare (type u32 n))
       (setf (krnp-g last-why) *grvadreno-why*
             (krnp-g last-why-kind) *grvadreno-why-kind*)
       (when (and (> n 0) (= *grvadreno-why* 0))
         (let ((tot (+ (* 2 n) 2)))
           (declare (type u32 tot))
           (setf (krnp-g last-nhdr) 2
                 (krnp-g last-hdr0) #x41445233
                 (krnp-g last-hdr1) (logior (logand *ad-footprint* #xFFFF)
                                            (ash (logand *ad-stack* #xFFFF) 16))
                 (krnp-g last-nwords) tot)
           (return-from kern-compile-target tot)))
       0))
    ;; 4: "i915" — raw Intel Gen9 EU SIMD16 (2-word header: 'I915', insn-count)
    (4
     (let ((n (grvi915-compile)))
       (declare (type u32 n))
       (setf (krnp-g last-why) *grvi915-why*
             (krnp-g last-why-kind) *grvi915-why-kind*)
       (when (and (> n 0) (= *grvi915-why* 0))
         (let ((tot (+ (* 4 n) 2)))
           (declare (type u32 tot))
           (setf (krnp-g last-nhdr) 2
                 (krnp-g last-hdr0) #x49393135
                 (krnp-g last-hdr1) n
                 (krnp-g last-nwords) tot)
           (return-from kern-compile-target tot)))
       0))
    (otherwise
     (setf (krnp-g last-why) +krnp-why-api+
           (krnp-g last-why-kind) tid)
     0)))

(krnp-entry kern-word "word" (idx)
  "32-bit word IDX (0 .. KERN-WORD-COUNT - 1) of the last compiled target blob."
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
           (case (krnp-g last-target)
             (0 (aref *gs-words* off))
             (1 (aref *rd-code* off))
             (2 (grvsm89-word off))
             (3 (let ((q (aref *ad-code* (ash off -1))))
                  (declare (type u64 q))
                  (wrap 32 (if (= (logand off 1) 0) q (ash q -32)))))
             (4 (let ((q (aref isa.i915::*eu-code* (ash off -1))))
                  (declare (type u64 q))
                  (wrap 32 (if (= (logand off 1) 0) q (ash q -32)))))
             (otherwise 0))))))

#+ctil (%engine 'kernplan)
