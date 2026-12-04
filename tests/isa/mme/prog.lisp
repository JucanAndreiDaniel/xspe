;; The macro unit as a guest, lowered to C (lower_mme) as well as evaluated: a macro that branches to itself for
;; ever is cut off after +MME-STEPS+ instructions (ScarletNX's MME_STEPS, [SCARLETNX]), counted and said once; a
;; second call starts again from 0 steps. Too slow for ctil --eval, so the test is the lowered program only.

(in-package :isa.mme)

(defparameter *loop* 0)                 ; the word the code reads at every pc
(declaim (type (unsigned-byte 32) *loop*))
(defun mme-fetch (pc) (declare (type (unsigned-byte 32) pc) (ignore pc)) *loop*)

(defvar *cpu* (make-mme))
(declaim (type mme *cpu*))

(defun report ()
  (host-write-string "cut ")
  (host-write-dec *mme-cut*)
  (host-write-string " steps ")
  (host-write-dec *mme-steps*)
  (host-write-string " running ")
  (host-write-dec (mme-running *cpu*))
  (host-newline))

(define-entry main "main" ()
  ;; branch when r0 is zero, annulled, to itself (pc + 0): never ends
  (setq *loop* (logior 7 (ash 1 5)))
  (mme-start *cpu* 0 0)
  (mme-run *cpu*)
  (report)
  ;; the same with a delay slot: the slot is the branch again
  (setq *loop* 7)
  (mme-start *cpu* 0 0)
  (mme-run *cpu*)
  (report))
