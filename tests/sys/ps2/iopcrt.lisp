;;;; iopcrt.lisp - tests of CreateThread's stack size near 2^32, lowered: the rounding to 256 is in 32 bits.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ps2autotests' kernel/iop/thread/create asks for a stack of #xFFFFFFFF
;;;; bytes, and a console answers KE_NO_MEMORY [PS2AUTOTESTS]. Lowered, as the
;;;; kit runs it: a size rounded past 32 bits would stop the program at its
;;;; type's check, which the evaluator does not make.

(in-package :sys.ps2)

(declaim (type (unsigned-byte 32) *fails*))
(defparameter *fails* 0)

(defmacro check (label got want)
  `(let ((g ,got) (w ,want))
     (if (= g w)
         (progn (host-write-string ,(format nil "ok ~A" label)) (host-newline))
         (progn (setq *fails* (+ *fails* 1))
                (host-write-string ,(format nil "FAIL ~A: got " label)) (host-write-hex g 8)
                (host-write-string " want ") (host-write-hex w 8) (host-newline)))))

(define-entry main "main" ()
  (stage-reset)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (setq *kern-log* 0)
  ;; iop_thread_t at #x60000: TH_C, option 0, entry #x61000, the stack size, priority 10
  (iop-mem-write32 #x60000 #x02000000) (iop-mem-write32 #x60004 0) (iop-mem-write32 #x60008 #x61000)
  (iop-mem-write32 #x60010 10)
  (iop-mem-write32 #x6000C #xFFFFFFFF)
  (check "stack size #xFFFFFFFF: KE_NO_MEMORY, its rounding to 256 wraps to 0"
         (wrap 32 (iop-create-thread #x60000)) (wrap 32 +ke-no-memory+))
  (iop-mem-write32 #x6000C #xFFFFFF00)
  (check "#xFFFFFF00: KE_NO_MEMORY, more than the IOP has" (wrap 32 (iop-create-thread #x60000)) (wrap 32 +ke-no-memory+))
  (iop-mem-write32 #x6000C #x800)
  (check "#x800: a thread" (if (logbitp 31 (wrap 32 (iop-create-thread #x60000))) 0 1) 1)
  nil)

#-ctil (main)
