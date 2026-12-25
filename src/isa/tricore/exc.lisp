;;;; exc.lisp - Infineon TriCore BTV trap and BIV interrupt dispatch, reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [TC16ARCH] Vol. 1 Ch. 5 (Interrupt System) and Ch. 6 (Trap System):
;;;;
;;;; Trap dispatch (exc codes +exc-mmu+(1) .. +exc-nmi+(8) -> architectural classes 0..7):
;;;;   1. Save upper context (CSA at FCX; PCXI gets UL=1, PIE=ICR.IE, PCPN=ICR.CCPN)
;;;;   2. A[11] <- PC for faults (classes 0..4), NPC for traps (classes 5..7: ASSERT, SYSCALL, NMI)
;;;;   3. D[15] <- TIN (8-bit Trap Identification Number)
;;;;   4. If old PSW.IS = 0, switch stack: A[10] <- ISP
;;;;   5. PSW <- Supervisor (IO=2), IS=1, PRS=0, CDE=0, CDC=0 (arithmetic flags kept)
;;;;   6. PC = NPC <- (BTV & ~0xFF) | (class << 5)   (32 bytes per trap class)
;;;;
;;;; Interrupt dispatch (when ICR.IE = 1 and ICR.PIPN > ICR.CCPN):
;;;;   1. Save upper context (PCXI records old ICR.IE and ICR.CCPN)
;;;;   2. A[11] <- PC (resumed by RFE)
;;;;   3. If old PSW.IS = 0, switch stack: A[10] <- ISP
;;;;   4. PSW <- Supervisor (IO=2), IS=1, PRS=0, CDE=0, CDC=0
;;;;   5. ICR.CCPN <- PIPN, ICR.IE <- 0, ICR.PIPN <- 0
;;;;   6. PC = NPC <- (BIV & ~1) | (PIPN << (VSS ? 3 : 5))  (VSS = BIV[0])

(in-package :isa.tricore)

(defun tc-raise-irq (cpu prio)
  "Assert pending interrupt with priority PRIO (1..255) into ICR.PIPN."
  (declare (type tricore cpu) (type (unsigned-byte 8) prio))
  (let* ((icr (tricore-icr cpu))
         (cur (bit-field icr +icr-pipn-shift+ 8)))
    (when (> prio cur)
      (setf (tricore-icr cpu)
            (logior (logand icr #xFF00FFFF) (ash prio +icr-pipn-shift+)))))
  0)

(defun tc-clear-irq (cpu)
  "Clear pending interrupt priority (ICR.PIPN <- 0)."
  (declare (type tricore cpu))
  (setf (tricore-icr cpu) (logand (tricore-icr cpu) #xFF00FFFF))
  0)

(defun tc-irq-pending-p (cpu)
  "Return pending interrupt priority (1..255) if deliverable (ICR.IE=1 and PIPN > CCPN), else 0."
  (declare (type tricore cpu))
  (let ((icr (tricore-icr cpu)))
    (if (= (logand icr +icr-ie-bit+) 0)
        0
        (let ((pipn (bit-field icr +icr-pipn-shift+ 8))
              (ccpn (logand icr +icr-ccpn-mask+)))
          (if (and (/= pipn 0) (> pipn ccpn)) pipn 0)))))

(defun tc-enter-handler-psw (cpu old-psw)
  "Switch to interrupt stack if old PSW.IS=0, and set PSW to Supervisor/IS=1/PRS=0/CDE=0/CDC=0."
  (declare (type tricore cpu) (type (unsigned-byte 32) old-psw))
  (when (= (bit-at old-psw 9) 0)
    (setf (aref (tricore-a cpu) 10) (tricore-isp cpu)))
  ;; Preserve flags [31:27], clear IO/IS/PRS/CDE/CDC [11:0], set IO=2 (Supervisor) | IS=1
  (setf (tricore-psw cpu) (logior (logand old-psw #xFFFFF000) #x00000A00))
  0)

(defun tc-take-trap (cpu code tin)
  "Deliver TriCore trap CODE (+exc-mmu+..+exc-nmi+) with TIN through BTV."
  (declare (type tricore cpu) (type (unsigned-byte 8) code tin))
  (let* ((old-psw (tricore-psw cpu))
         (class (logand (- code 1) 7))
         (ret-pc (if (>= code +exc-assert+) (tricore-npc cpu) (tricore-pc cpu)))
         (vec (logior (logand (tricore-btv cpu) #xFFFFFF00) (ash class 5))))
    (declare (type (unsigned-byte 32) old-psw ret-pc vec)
             (type (unsigned-byte 8) class))
    (setf (tricore-exc cpu) 0)
    (tc-save-upper-ctx cpu)
    (setf (aref (tricore-a cpu) 11) ret-pc
          (aref (tricore-d cpu) 15) tin)
    (tc-enter-handler-psw cpu old-psw)
    (setf (tricore-pc cpu) vec
          (tricore-npc cpu) vec))
  0)

(defun tc-take-interrupt (cpu prio)
  "Deliver TriCore hardware interrupt at priority PRIO (1..255) through BIV."
  (declare (type tricore cpu) (type (unsigned-byte 8) prio))
  (let* ((old-psw (tricore-psw cpu))
         (ret-pc (tricore-pc cpu))
         (biv (tricore-biv cpu))
         (shift (if (/= (logand biv 1) 0) 3 5))
         (vec (logior (logand biv #xFFFFFFFE) (ash prio shift))))
    (declare (type (unsigned-byte 32) old-psw ret-pc biv vec)
             (type (unsigned-byte 8) shift))
    (tc-save-upper-ctx cpu)
    (setf (aref (tricore-a cpu) 11) ret-pc)
    (tc-enter-handler-psw cpu old-psw)
    ;; Update ICR: CCPN <- prio, IE <- 0, clear PIPN
    (setf (tricore-icr cpu) (logior (logand (tricore-icr cpu) #xFF007F00) prio)
          (tricore-pc cpu) vec
          (tricore-npc cpu) vec))
  0)

(defun tc-reset (cpu pc cpuid)
  "Architectural reset of TriCore CPU state (Supervisor mode, MPU off, ICR=0, PC=PC)."
  (declare (type tricore cpu) (type (unsigned-byte 32) pc cpuid))
  (dotimes (i 16)
    (setf (aref (tricore-d cpu) i) 0
          (aref (tricore-a cpu) i) 0))
  (dotimes (i 32) (setf (aref (tricore-dprs cpu) i) 0))
  (dotimes (i 16) (setf (aref (tricore-cprs cpu) i) 0))
  (dotimes (i 4)
    (setf (aref (tricore-dpre cpu) i) 0
          (aref (tricore-dpwe cpu) i) 0
          (aref (tricore-cpxe cpu) i) 0))
  (setf (tricore-psw cpu) #x00000B80
        (tricore-pcxi cpu) 0
        (tricore-fcx cpu) 0
        (tricore-lcx cpu) 0
        (tricore-syscon cpu) 0
        (tricore-btv cpu) 0
        (tricore-biv cpu) 0
        (tricore-icr cpu) 0
        (tricore-isp cpu) 0
        (tricore-cpu-id cpu) cpuid
        (tricore-core-id cpu) 0
        (tricore-pc cpu) pc
        (tricore-npc cpu) pc
        (tricore-exc cpu) 0
        (tricore-tin cpu) 0
        (tricore-stop cpu) 0
        (tricore-refused cpu) 0)
  0)
