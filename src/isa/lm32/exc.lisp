;;;; exc.lisp - LatticeMico32 EBA/DEBA exception, debug and interrupt vector dispatch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [LM32PRM] chapter 2 (Exceptions, Table 6):
;;;;   8 architectural vectors at 32-byte (#x20) spacing from EBA (non-debug, or
;;;;   DEBA when DC.RE [bit 1] = 1) and DEBA (debug exceptions):
;;;;     #x00  Reset
;;;;     #x20  Breakpoint (DEBA; break, BP0..3, DC.SS single-step)
;;;;     #x40  Instruction Bus Error (EBA / DEBA if DC.RE)
;;;;     #x60  Watchpoint (DEBA; WP0..3)
;;;;     #x80  Data Bus Error (EBA / DEBA if DC.RE)
;;;;     #xA0  Divide by Zero (EBA / DEBA if DC.RE)
;;;;     #xC0  Interrupt (EBA / DEBA if DC.RE; IE.IE=1 and (IP & IM) != 0)
;;;;     #xE0  System Call (EBA / DEBA if DC.RE; scall)

(in-package :isa.lm32)

;;; ---- Vector offsets ([LM32PRM] Table 6) -----------------------------------

(defconstant +lm32-vec-reset+   #x00)
(defconstant +lm32-vec-break+   #x20)
(defconstant +lm32-vec-ibus+    #x40)
(defconstant +lm32-vec-watch+   #x60)
(defconstant +lm32-vec-dbus+    #x80)
(defconstant +lm32-vec-divzero+ #xA0)
(defconstant +lm32-vec-irq+     #xC0)
(defconstant +lm32-vec-scall+   #xE0)

;;; ---- Declarative exception-to-vector table --------------------------------

(defmacro def-lm32-exc-table (&body rows)
  "Generate LM32-EXC-OFFSET and LM32-EXC-DEBUG-P from declarative (code offset debug-p) rows."
  `(progn
     (defun lm32-exc-offset (code)
       (declare (type (unsigned-byte 8) code))
       (cond
         ,@(mapcar (lambda (r) `((= code ,(first r)) ,(second r))) rows)
         (t +lm32-vec-break+)))
     (defun lm32-exc-debug-p (code)
       (declare (type (unsigned-byte 8) code))
       (cond
         ,@(loop for r in rows
                 when (third r)
                   collect `((= code ,(first r)) 1))
         (t 0)))))

(def-lm32-exc-table
  (+exc-break+       +lm32-vec-break+   t)
  (+exc-hw-break+    +lm32-vec-break+   t)
  (+exc-step+        +lm32-vec-break+   t)
  (+exc-ibus-error+  +lm32-vec-ibus+    nil)
  (+exc-watchpoint+  +lm32-vec-watch+   t)
  (+exc-bus-error+   +lm32-vec-dbus+    nil)
  (+exc-divide-zero+ +lm32-vec-divzero+ nil)
  (+exc-irq+         +lm32-vec-irq+     nil)
  (+exc-scall+       +lm32-vec-scall+   nil)
  (+exc-illegal+     +lm32-vec-ibus+    nil)
  (+exc-user+        +lm32-vec-scall+   nil))

;;; ---- Exception state save, IRQ control and vector dispatch ----------------

(defun lm32-enter-exception (cpu is-debug)
  "Save PC into EA (r30) or BA (r31) and copy IE.IE into EIE/BIE while clearing IE.IE."
  (declare (type lm32 cpu) (type (unsigned-byte 8) is-debug))
  (let* ((ie (aref (lm32-csr cpu) +csr-ie+))
         (ie0 (logand ie 1)))
    (declare (type (unsigned-byte 32) ie) (type (unsigned-byte 8) ie0))
    (if (/= is-debug 0)
        (progn (setf (aref (lm32-r cpu) 31) (lm32-pc cpu)
                     (aref (lm32-csr cpu) +csr-ie+) (logior (logand ie 2) (ash ie0 2))))
        (progn (setf (aref (lm32-r cpu) 30) (lm32-pc cpu)
                     (aref (lm32-csr cpu) +csr-ie+) (logior (logand ie 4) (ash ie0 1)))))
    (setf (lm32-exc-entered cpu) 1))
  nil)

(defun lm32-raise-irq (cpu irq)
  "Assert external interrupt line IRQ (0..31) in IP CSR (index 2)."
  (declare (type lm32 cpu) (type (unsigned-byte 8) irq))
  (let ((csr (lm32-csr cpu)))
    (setf (aref csr +csr-ip+) (logior (aref csr +csr-ip+) (wrap 32 (ash 1 (logand irq 31))))))
  nil)

(defun lm32-clear-irq (cpu irq)
  "Deassert external interrupt line IRQ (0..31) in IP CSR (index 2)."
  (declare (type lm32 cpu) (type (unsigned-byte 8) irq))
  (let ((csr (lm32-csr cpu)))
    (setf (aref csr +csr-ip+) (logandc2 (aref csr +csr-ip+) (wrap 32 (ash 1 (logand irq 31))))))
  nil)

(defun lm32-take-exception (cpu code)
  "Deliver exception CODE via EBA or DEBA (honouring DC.RE bit 1) and clear lm32-exc."
  (declare (type lm32 cpu) (type (unsigned-byte 8) code))
  (let* ((csr (lm32-csr cpu))
         (is-debug (lm32-exc-debug-p code))
         (offset (lm32-exc-offset code))
         (remap (bit-at (aref csr +csr-dc+) 1))
         (base (if (or (/= is-debug 0) (/= remap 0))
                   (logand (aref csr +csr-deba+) #xFFFFFF00)
                   (logand (aref csr +csr-eba+) #xFFFFFF00)))
         (vec (logior base offset)))
    (declare (type (unsigned-byte 8) is-debug remap)
             (type (unsigned-byte 32) offset base vec))
    (when (= (lm32-exc-entered cpu) 0)
      (lm32-enter-exception cpu is-debug))
    (setf (lm32-pc cpu) vec
          (lm32-npc cpu) (wrap 32 (+ vec 4))
          (lm32-exc cpu) 0
          (lm32-exc-entered cpu) 0))
  nil)

(defun lm32-check-interrupt (cpu)
  "Deliver pending unmasked external interrupt when IE.IE = 1 and (IP & IM) != 0 -> 1 or 0."
  (declare (type lm32 cpu))
  (let* ((csr (lm32-csr cpu))
         (ie (aref csr +csr-ie+)))
    (declare (type (unsigned-byte 32) ie))
    (if (and (/= (logand ie 1) 0)
             (/= (logand (aref csr +csr-ip+) (aref csr +csr-im+)) 0))
        (progn
          (setf (lm32-exc-entered cpu) 0)
          (lm32-take-exception cpu +exc-irq+)
          1)
        0)))

(defun lm32-reset (cpu)
  "Full architectural reset: clear GPRs/CSRs/counters and start at EBA + #x00."
  (declare (type lm32 cpu))
  (dotimes (i 32)
    (setf (aref (lm32-r cpu) i) 0
          (aref (lm32-csr cpu) i) 0))
  (setf (lm32-icc-count cpu) 0
        (lm32-dcc-count cpu) 0
        (lm32-exc-entered cpu) 0
        (lm32-exc cpu) 0
        (lm32-user-op cpu) 0
        (lm32-pc cpu) 0
        (lm32-npc cpu) 4)
  nil)
