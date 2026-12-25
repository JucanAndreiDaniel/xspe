;;;; sys.lisp - Zilog eZ80 system-mode interrupts (NMI, IM 0/1/2 with 24-bit IVECT table), MADL stacking & hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [EZ80UM] chapter 5 (Interrupts & Exception Processing):
;;;;   - NMI (rising-edge triggered): saves IFF2 <- IFF1, clears IFF1, wakes HALT/SLP, pushes PC
;;;;     (plus MADL mode marker 2+old_ADL onto SPL when MADL=1 and forces ADL=1), jumps to #x000066
;;;;     (or {MBASE, #x0066} in pure Z80 mode).
;;;;   - Maskable IRQ (level-triggered, requires IFF1=1 and eidelay=0): wakes HALT/SLP, clears IFF1/IFF2,
;;;;     pushes PC (plus MADL mode marker when MADL=1 and forces ADL=1):
;;;;       IM 0: executes RST vector (ivec & #x38) when (ivec & #xC7) == #xC7; other bus opcodes fault
;;;;       IM 1: jumps to #x000038 (or {MBASE, #x0038} in Z80 mode)
;;;;       IM 2: in ADL mode (or MADL=1), fetches 16-bit jump-table pointer from 2-byte aligned
;;;;             {I[15:0], IVECT[7:0] & #xFE} and jumps to {I[15:8], addr16} ([EZ80UM] ch. 5);
;;;;             in Z80 mode (ADL=0, MADL=0), fetches 16-bit ISR address from
;;;;             {MBASE, I[7:0], IVECT[7:0] & #xFE} and forms {MBASE, addr16}.

(in-package :isa.ez80)

(declaim (notinline ez80-reti-hook ez80-irq-ack-hook))

(defun ez80-reti-hook (cpu)
  "Overridable RETI / RETI.L peripheral acknowledge hook."
  (declare (type ez80 cpu) (ignore cpu))
  nil)

(defun ez80-irq-ack-hook (cpu)
  "Overridable Interrupt Acknowledge hook -> 8-bit bus vector/opcode (defaults to EZ80-IVEC)."
  (declare (type ez80 cpu))
  (ez80-ivec cpu))

(defun ez80-int-push-pc (cpu)
  "Push current PC onto active stack (SPL if ADL=1, SPS if ADL=0); if MADL=1 push mode marker & enter ADL=1."
  (declare (type ez80 cpu))
  (let ((pc (ez80-pc cpu))
        (old-adl (ez80-adl cpu)))
    (declare (type (unsigned-byte 32) pc) (type (unsigned-byte 8) old-adl))
    (if (/= old-adl 0)
        (progn
          (ez80-push-spl8 cpu (ldb (byte 8 16) pc))
          (ez80-push-spl8 cpu (ldb (byte 8 8) pc))
          (ez80-push-spl8 cpu (logand pc #xFF)))
        (progn
          (ez80-push-sps8 cpu (ldb (byte 8 8) pc))
          (ez80-push-sps8 cpu (logand pc #xFF))))
    (when (/= (ez80-madl cpu) 0)
      (ez80-push-spl8 cpu (+ 2 old-adl))
      (setf (ez80-adl cpu) 1)))
  nil)

(defun ez80-serve-nmi (cpu)
  "Service Non-Maskable Interrupt (#x000066 or {MBASE, #x0066})."
  (declare (type ez80 cpu))
  (setf (ez80-halt cpu) 0
        (ez80-slp cpu) 0
        (ez80-iff2 cpu) (ez80-iff1 cpu)
        (ez80-iff1 cpu) 0
        (ez80-eidelay cpu) 0)
  (ez80-int-push-pc cpu)
  (let ((dst (if (/= (ez80-adl cpu) 0)
                 #x000066
                 (logior (ash (ez80-mbase cpu) 16) #x0066))))
    (declare (type (unsigned-byte 32) dst))
    (setf (ez80-pc cpu) dst (ez80-npc cpu) dst))
  nil)

(defun ez80-serve-irq (cpu)
  "Service maskable IRQ under IM 0, IM 1, or IM 2 (2-byte IVECT entries in both ADL and Z80 mode, [EZ80UM] ch. 5)."
  (declare (type ez80 cpu))
  (setf (ez80-halt cpu) 0
        (ez80-slp cpu) 0
        (ez80-iff1 cpu) 0
        (ez80-iff2 cpu) 0
        (ez80-eidelay cpu) 0)
  (let ((vec (ez80-irq-ack-hook cpu))
        (im (ez80-im cpu)))
    (declare (type (unsigned-byte 8) vec im))
    ;; IM 0: only RST opcodes ((vec & #xC7) == #xC7) and NOP (#x00) are handled here; refuse arbitrary bus bytes
    (when (and (= im 0) (/= (logand vec #xC7) #xC7))
      (unless (= vec #x00)
        (setf (ez80-exc cpu) +exc-illegal+))
      (return-from ez80-serve-irq nil))
    (ez80-int-push-pc cpu)
    (let* ((adl (ez80-adl cpu))
           (dst (case im
                  (2 (if (/= adl 0)
                         ;; ADL mode ([EZ80UM] ch. 5): 2-byte pointer at {I[15:0], vec & #xFE} -> {I[15:8], addr16}
                         (let* ((ireq (ez80-i cpu))
                                (hi-bank (ash (logand (ash ireq -8) #xFF) 16))
                                (ta (logand (logior (ash ireq 8) (logand vec #xFE)) #xFFFFFF))
                                (b0 (mem-read 8 ta :le))
                                (b1 (mem-read 8 (logand (+ ta 1) #xFFFFFF) :le)))
                           (logior hi-bank b0 (ash b1 8)))
                         ;; Z80 mode: 2-byte pointer at {MBASE, I[7:0], vec & #xFE} -> {MBASE, addr16}
                         (let* ((mb (ash (ez80-mbase cpu) 16))
                                (ta (logior mb (ash (logand (ez80-i cpu) #xFF) 8) (logand vec #xFE)))
                                (b0 (mem-read 8 ta :le))
                                (b1 (mem-read 8 (logior mb (logand (+ ta 1) #xFFFF)) :le)))
                           (logior mb b0 (ash b1 8)))))
                  (0 (let ((rst-addr (logand vec #x38)))
                       (if (/= adl 0)
                           rst-addr
                           (logior (ash (ez80-mbase cpu) 16) rst-addr))))
                  (t (if (/= adl 0)
                         #x000038
                         (logior (ash (ez80-mbase cpu) 16) #x0038))))))
      (declare (type (unsigned-byte 32) dst))
      (setf (ez80-pc cpu) dst (ez80-npc cpu) dst)))
  nil)

(defun ez80-check-irqs (cpu)
  "Check pending NMI (edge) and IRQ (level, IFF1=1, eidelay=0); returns 1 if serviced, else 0."
  (declare (type ez80 cpu))
  (let* ((nmi-now (ez80-nmi cpu))
         (nmi-edge (and (/= nmi-now 0) (= (ez80-nmilast cpu) 0))))
    (setf (ez80-nmilast cpu) nmi-now)
    (when nmi-edge
      (ez80-serve-nmi cpu)
      (return-from ez80-check-irqs 1)))
  (when (and (/= (ez80-irq cpu) 0)
             (/= (ez80-iff1 cpu) 0)
             (= (ez80-eidelay cpu) 0))
    (ez80-serve-irq cpu)
    (return-from ez80-check-irqs 1))
  0)

;;; ---- External Interrupt Line Helpers ---------------------------------------

(defun ez80-raise-irq (cpu vec)
  "Assert external IRQ with 8-bit IVECT/bus vector VEC."
  (declare (type ez80 cpu) (type (unsigned-byte 8) vec))
  (setf (ez80-ivec cpu) vec (ez80-irq cpu) 1)
  nil)

(defun ez80-clear-irq (cpu)
  (declare (type ez80 cpu))
  (setf (ez80-irq cpu) 0) nil)

(defun ez80-raise-nmi (cpu)
  (declare (type ez80 cpu))
  (setf (ez80-nmi cpu) 1) nil)

(defun ez80-clear-nmi (cpu)
  (declare (type ez80 cpu))
  (setf (ez80-nmi cpu) 0) nil)
