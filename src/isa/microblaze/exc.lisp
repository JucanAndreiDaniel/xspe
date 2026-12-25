;;;; exc.lisp - MicroBlaze hardware exception, interrupt, break vector dispatch and reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MBREF] chapter 2 (Exceptions and Interrupts):
;;;;   Vector table at C_BASE_VECTORS (mb-vec-base, default #x00000000):
;;;;     #x00  Reset
;;;;     #x08  User Vector (software exception via brki rD, #x08)
;;;;     #x10  Interrupt (r14 <- PC, IE <- 0, UMS <- UM, UM <- 0, VMS <- VM, VM <- 0)
;;;;     #x18  Break (r16 <- PC, BIP <- 1, UMS <- UM, UM <- 0, VMS <- VM, VM <- 0)
;;;;     #x20  Hardware Exception (r17 <- PC, EIP <- 1, EE <- 0, UMS <- UM, UM <- 0,
;;;;           VMS <- VM, VM <- 0; ESR.DS <- 1 & BTR <- branch target if in delay slot)

(in-package :isa.microblaze)

;;; ---- Vector offsets relative to C_BASE_VECTORS ----------------------------

(defconstant +mb-vec-reset+ #x00)
(defconstant +mb-vec-user+  #x08)
(defconstant +mb-vec-irq+   #x10)
(defconstant +mb-vec-brk+   #x18)
(defconstant +mb-vec-exc+   #x20)

;;; ---- Declarative exception-to-ESR table -----------------------------------

(defmacro def-mb-exc-table (&body rows)
  "Generate MB-EXC-TO-ESR mapping internal mb-exc codes to ESR.EC values.
   Rows: (exc-const esr-ec preserve-esr-p)."
  `(progn
     (defun mb-exc-esr-ec (code)
       (declare (type (unsigned-byte 8) code))
       (cond
         ,@(mapcar (lambda (r) `((= code ,(first r)) ,(second r))) rows)
         (t +esr-ec-illegal+)))
     (defun mb-exc-preserve-esr-p (code)
       (declare (type (unsigned-byte 8) code))
       (cond
         ,@(loop for r in rows
                 when (third r)
                   collect `((= code ,(first r)) 1))
         (t 0)))))

(def-mb-exc-table
  (+exc-fsl+        +esr-ec-fsl+        nil)
  (+exc-unaligned+  +esr-ec-unaligned+  t)
  (+exc-illegal+    +esr-ec-illegal+    nil)
  (+exc-ibus+       +esr-ec-ibus+       nil)
  (+exc-dbus+       +esr-ec-dbus+       nil)
  (+exc-divzero+    +esr-ec-divzero+    nil)
  (+exc-fpu+        +esr-ec-fpu+        nil)
  (+exc-privileged+ +esr-ec-privileged+ nil)
  (+exc-stack-prot+ +esr-ec-stack-prot+ t)
  (+exc-dprot+      +esr-ec-dprot+      t)
  (+exc-iprot+      +esr-ec-iprot+      t)
  (+exc-dtlb-miss+  +esr-ec-dtlb-miss+  t)
  (+exc-itlb-miss+  +esr-ec-itlb-miss+  t))

;;; ---- Internal vector jump helper ------------------------------------------

(defun mb-jump-vector (cpu offset)
  "Transfer execution immediately to C_BASE_VECTORS + OFFSET, clearing delay/IMM state."
  (declare (type microblaze cpu) (type (unsigned-byte 32) offset))
  (let ((vec (wrap 32 (+ (mb-vec-base cpu) offset))))
    (declare (type (unsigned-byte 32) vec))
    (setf (mb-pc cpu) vec
          (mb-npc cpu) (wrap 32 (+ vec 4))
          (mb-nnpc cpu) (wrap 32 (+ vec 8))
          (mb-jmp cpu) 0
          (mb-in-delay cpu) 0
          (mb-imm-valid cpu) 0
          (mb-imm-val cpu) 0
          (mb-imm-set cpu) 0
          (mb-exc cpu) 0))
  nil)

;;; ---- Hardware exception, interrupt and break dispatch ---------------------

(defun mb-take-exception (cpu code)
  "Deliver hardware exception CODE through C_BASE_VECTORS + #x20."
  (declare (type microblaze cpu) (type (unsigned-byte 8) code))
  (with-isa (microblaze)
    (let ((esr (if (/= (mb-exc-preserve-esr-p code) 0)
                   (mb-esr cpu)
                   (mb-exc-esr-ec code))))
      (declare (type (unsigned-byte 32) esr))
      (when (/= (mb-in-delay cpu) 0)
        (setq esr (logior esr #x1000))
        (setf (mb-btr cpu) (mb-btr-next cpu)))
      (setf (mb-esr cpu) esr))
    (set-reg gpr 17 (mb-pc cpu))
    (mb-msr-enter-mode :set #x0200 :clear #x0100) ; EIP=1, EE=0, save & clear UM/VM
    (mb-jump-vector cpu +mb-vec-exc+))
  nil)

(defun mb-take-interrupt (cpu)
  "Deliver external hardware interrupt through C_BASE_VECTORS + #x10."
  (declare (type microblaze cpu))
  (with-isa (microblaze)
    (setf (mb-irq-pending cpu) 0)
    (set-reg gpr 14 (mb-pc cpu))
    (mb-msr-enter-mode :set 0 :clear #x0002)      ; IE=0, save & clear UM/VM
    (mb-jump-vector cpu +mb-vec-irq+))
  nil)

(defun mb-take-break (cpu)
  "Deliver external hardware break through C_BASE_VECTORS + #x18."
  (declare (type microblaze cpu))
  (with-isa (microblaze)
    (setf (mb-brk-pending cpu) 0)
    (set-reg gpr 16 (mb-pc cpu))
    (mb-msr-enter-mode :set #x0008 :clear 0)      ; BIP=1, save & clear UM/VM
    (mb-jump-vector cpu +mb-vec-brk+))
  nil)

(defun mb-check-pending (cpu)
  "Deliver pending hardware break or interrupt when unmasked and outside delay/IMM.
   Returns 1 if an event was taken, else 0."
  (declare (type microblaze cpu))
  (let ((msr (mb-msr cpu)))
    (declare (type (unsigned-byte 32) msr))
    (cond
      ((and (= (mb-in-delay cpu) 0)
            (= (mb-imm-valid cpu) 0)
            (/= (mb-brk-pending cpu) 0)
            (= (bit-at msr 3) 0))                 ; BIP == 0
       (mb-take-break cpu)
       1)
      ((and (= (mb-in-delay cpu) 0)
            (= (mb-imm-valid cpu) 0)
            (/= (mb-irq-pending cpu) 0)
            (/= (bit-at msr 1) 0)                 ; IE == 1
            (= (bit-at msr 3) 0)                  ; BIP == 0
            (= (bit-at msr 9) 0))                 ; EIP == 0
       (mb-take-interrupt cpu)
       1)
      (t 0))))

;;; ---- Processor Reset & PVR initialisation ---------------------------------

(defun mb-init-pvr (cpu)
  "Populate Processor Version Registers (PVR0..PVR12) matching active model + MMU."
  (declare (type microblaze cpu))
  (let ((pvr (mb-pvr cpu)))
    (dotimes (i 13) (setf (aref pvr i) 0))
    ;; PVR0: BS(28), MUL(27), FPU(25), EXC(24), MMU(23), PVR_BASIC(31), ENDI(21)
    (setf (aref pvr 0)
          (with-isa (microblaze)
            (logior #x9F800000 (feature-case (:little-endian #x00200000) (t 0)))))
    ;; PVR2: DIV, BARREL, MUL, PCMP, FPU, MMU feature bits
    (setf (aref pvr 2) #x3FE00000)
    ;; PVR11: MMU_TYPE=3 (virtual memory), 64 UTLB entries, 16 zones
    (setf (aref pvr 11) #xC0000000))
  nil)

(defun mb-reset (cpu)
  "Full architectural reset: clear GPRs/SPRs/UTLB, init PVRs, start at C_BASE_VECTORS."
  (declare (type microblaze cpu))
  (dotimes (i 32) (setf (aref (mb-r cpu) i) 0))
  (dotimes (i 16) (setf (aref (mb-fsl cpu) i) 0))
  (dotimes (i 64) (setf (aref (mb-spr cpu) i) 0))
  (mb-tlb-flush cpu)
  (mb-init-pvr cpu)
  (setf (mb-msr cpu) 0 (mb-ear cpu) 0 (mb-esr cpu) 0 (mb-fsr cpu) 0
        (mb-btr cpu) 0 (mb-edr cpu) 0 (mb-slr cpu) 0 (mb-shr cpu) 0
        (mb-pid cpu) 0 (mb-zpr cpu) 0 (mb-tlbx cpu) 0 (mb-tlblo cpu) 0
        (mb-tlbhi cpu) 0 (mb-lr-valid cpu) 0 (mb-lr-addr cpu) 0
        (mb-irq-pending cpu) 0 (mb-brk-pending cpu) 0 (mb-btr-next cpu) 0)
  (mb-jump-vector cpu +mb-vec-reset+)
  nil)
