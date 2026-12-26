;; the RSX's signals on host threads (spu.lisp, "the RSX's signals and SPUs on host threads"): a FIFO that acquires
;; label 66 and then writes a report and releases label 67. After the acquire both wait until the SPU with code to run
;; has run RSX-SPU-LEAD instructions more; with no such SPU, and in the deterministic mode, they come at once; an SPU
;; that stands still holds them RSX-SPU-WAIT-MAX and no longer
(in-package :sys.ps3.lv2)

(defconstant +ctxp+ #x00200700)
(defconstant +io+ #x30100000)
(defconstant +label-in+ 66)
(defconstant +label-out+ 67)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *round-source*
    '((NV406E_SEMAPHORE_OFFSET #x420) (NV406E_SEMAPHORE_ACQUIRE 1) (NV4097_GET_REPORT #x01000100)
      (NV406E_SEMAPHORE_OFFSET #x430) (NV406E_SEMAPHORE_RELEASE 7))))
(defmacro define-round ()
  (let ((words (rsx-assemble 0 *round-source*)))
    `(progn
       (declaim (type (simple-array (unsigned-byte 32) (,(length words))) *round*))
       (defparameter *round* (make-array ,(length words) :element-type '(unsigned-byte 32) :initial-contents ',words)))))
(define-round)

(declaim (type ppu *cpu*))
(defvar *cpu* (make-ppu))

(defun label (i) (declare (type (unsigned-byte 32) i)) (+ *gcm-labels* (* 16 i)))
(defun report-time () (mem-read 32 (+ *gcm-labels* #x1400 #x100 4)))

(defun say-state (what)
  "WHAT, then: the RSX is blocked (1) or idle, the report is there, the released label"
  (host-write-string what)
  (host-write-string ": blocked ") (host-write-udec (if (= (rsx-status *gcm-rsx*) +rsx-blocked+) 1 0))
  (host-write-string ", report ") (host-write-udec (if (= (report-time) 0) 0 1))
  (host-write-string ", label ") (host-write-udec (mem-read 32 (label +label-out+)))
  (host-newline))

(defun begin-round ()
  "the round's commands at PUT, both labels and the report 0, run up to the acquire"
  (let ((at (mem-read 32 *gcm-control*)))
    (declare (type (unsigned-byte 32) at))
    (mem-write 32 (label +label-in+) 0)
    (mem-write 32 (label +label-out+) 0)
    (mem-write 32 (+ *gcm-labels* #x1400 #x100 4) 0)
    (dotimes (i (length *round*)) (mem-write 32 (+ +io+ at (* 4 i)) (aref *round* i)))
    (mem-write 32 *gcm-control* (+ at (* 4 (length *round*))))
    (gcm-service)))

(defun acquire ()
  (mem-write 32 (label +label-in+) 1)
  (gcm-service))

(defun spu-ran (slot n)
  (declare (type (unsigned-byte 32) slot n))
  (setf (isa.spu:spu-insn-count (spu-cpu slot)) (wrap 64 (+ (isa.spu:spu-insn-count (spu-cpu slot)) n)))
  (gcm-service))

(define-entry main "main" ()
  (hle-reset)
  (call-hle "cellGcmSys" "_cellGcmInitBody" *cpu* +ctxp+ #x10000 #x100000 +io+)
  (sched-host-set 1)
  (begin-round)
  (say-state "before the label")
  (acquire)
  (say-state "no SPU")
  (let ((slot (spu-alloc spu-owner-none 0)))
    (declare (type (unsigned-byte 32) slot))
    (spu-go slot 0)
    (begin-round)
    (spu-ran slot 1000000)               ; before the acquire: does not count
    (acquire)
    (say-state "an SPU, no step since")
    (spu-ran slot (- rsx-spu-lead 1))
    (say-state "one instruction short")
    (spu-ran slot 1)
    (say-state "the lead")
    ;; it stands still: the bound ends the wait, and is counted
    (begin-round)
    (acquire)
    (let ((t0 *rsx-spu-since*))
      (declare (type (unsigned-byte 64) t0))
      (loop (gcm-service) (when (/= (mem-read 32 (label +label-out+)) 0) (return)))
      (host-write-string "stands still: the bound was kept ")
      (host-write-udec (if (>= (- (clock-now) t0) rsx-spu-wait-max) 1 0))
      (host-write-string ", gave up ") (host-write-udec (wrap 32 *rsx-spu-gaveup*)) (host-newline))
    (sched-host-set 0)
    (begin-round)
    (acquire)
    (say-state "deterministic")))
