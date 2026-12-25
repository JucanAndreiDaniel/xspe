;;;; sys.lisp - MOS 6502 / WDC 65C02 / WDC 65C816S system/interrupt control, vectors and 24-bit bank helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MCS6500] ch. 9, [W65C02S] ch. 7 (WAI/STP/D-clear), [W65C816S] ch. 2 & 4 (Emulation vs Native E flag,
;;;; COP/BRK/ABORT/NMI/RESET/IRQ vectors #xFFE4..#xFFFF, PBR/DBR 24-bit bank addressing):
;;;;   6502 / 65C02 / 65C816 Emulation (E=1) vectors:
;;;;     #xFFF4 COP (65C816), #xFFF8 ABORT (65C816), #xFFFA NMI, #xFFFC RESET, #xFFFE IRQ/BRK
;;;;   65C816 Native (E=0) vectors:
;;;;     #xFFE4 COP, #xFFE6 BRK, #xFFE8 ABORT, #xFFEA NMI, #xFFEE IRQ (RESET always enters E=1 at #xFFFC)

(in-package :isa.m6502)

;;; ---- Vector selector codes for M6502-VECTOR-ADDR (static-subset u8) --------

(defconstant +m6502-vec-reset+ 0)
(defconstant +m6502-vec-nmi+   1)
(defconstant +m6502-vec-irq+   2)
(defconstant +m6502-vec-brk+   3)
(defconstant +m6502-vec-cop+   4)
(defconstant +m6502-vec-abort+ 5)

;;; ---- Hardware Interrupt & Pin Control Helpers ------------------------------

(defun m6502-raise-irq (cpu)
  "Assert active-low IRQ line (level-triggered; masked when P.I = 1)."
  (declare (type m6502 cpu))
  (setf (m6502-irq cpu) 1) nil)

(defun m6502-clear-irq (cpu)
  "Deassert IRQ line."
  (declare (type m6502 cpu))
  (setf (m6502-irq cpu) 0) nil)

(defun m6502-raise-nmi (cpu)
  "Assert NMI edge latch (non-maskable; cleared when CPU takes NMI sequence)."
  (declare (type m6502 cpu))
  (setf (m6502-nmi cpu) 1) nil)

(defun m6502-clear-nmi (cpu)
  "Clear pending NMI edge latch."
  (declare (type m6502 cpu))
  (setf (m6502-nmi cpu) 0) nil)

(defun m6502-raise-reset (cpu)
  "Assert RESET pin (next step executes architectural RESET sequence)."
  (declare (type m6502 cpu))
  (setf (m6502-rst cpu) 1) nil)

(defun m6502-raise-abort (cpu)
  "Assert W65C816S ABORTB pin (next step enters #xFFE8 native or #xFFF8 emulation vector)."
  (declare (type m6502 cpu))
  (setf (m6502-abort cpu) 1) nil)

(defun m6502-clear-abort (cpu)
  "Clear pending W65C816S ABORTB latch."
  (declare (type m6502 cpu))
  (setf (m6502-abort cpu) 0) nil)

(defun m6502-set-rdy (cpu val)
  "Drive RDY line (1 = ready, 0 = hold CPU on read cycles)."
  (declare (type m6502 cpu) (type (unsigned-byte 8) val))
  (setf (m6502-rdy cpu) (if (/= val 0) 1 0)) nil)

;;; ---- 65C816 24-bit Bank Addressing & Emulation/Native Mode Queries ---------

(defun m6502-pc24 (cpu)
  "Form 24-bit program address (PBR << 16) | PC ([W65C816S])."
  (declare (type m6502 cpu))
  (logior (ash (m6502-pbr cpu) 16) (m6502-pc cpu)))

(defun m6502-data24 (cpu addr16)
  "Form 24-bit data address (DBR << 16) | ADDR16 ([W65C816S])."
  (declare (type m6502 cpu) (type (unsigned-byte 16) addr16))
  (logior (ash (m6502-dbr cpu) 16) addr16))

(defun m6502-native-p (cpu)
  "Return 1 when W65C816S is in Native mode (E=0), 0 in Emulation mode (E=1)."
  (declare (type m6502 cpu))
  (if (= (m6502-e cpu) 0) 1 0))

(defun m6502-a16-p (cpu)
  "Return 1 when W65C816S accumulator is 16-bit (E=0 and P.M=0), else 0."
  (declare (type m6502 cpu))
  (if (and (= (m6502-e cpu) 0) (= (logand (m6502-p cpu) #x20) 0)) 1 0))

(defun m6502-xy16-p (cpu)
  "Return 1 when W65C816S index registers X/Y are 16-bit (E=0 and P.X=0), else 0."
  (declare (type m6502 cpu))
  (if (and (= (m6502-e cpu) 0) (= (logand (m6502-p cpu) #x10) 0)) 1 0))

(defun m6502-vector-addr (cpu kind)
  "Return architectural vector address for KIND (+m6502-vec-*) under active Emulation (E=1) or Native (E=0) mode."
  (declare (type m6502 cpu) (type (unsigned-byte 8) kind))
  (let ((native (= (m6502-e cpu) 0)))
    (case kind
      (0 #xFFFC)                                 ; RESET always uses #xFFFC (enters E=1)
      (1 (if native #xFFEA #xFFFA))              ; NMI
      (2 (if native #xFFEE #xFFFE))              ; IRQ
      (3 (if native #xFFE6 #xFFFE))              ; BRK
      (4 (if native #xFFE4 #xFFF4))              ; COP (65C816)
      (5 (if native #xFFE8 #xFFF8))              ; ABORT (65C816)
      (t #xFFFE))))

(defun m6502-int-pending-p (cpu)
  "Return 1 if RESET, ABORT, NMI, or an unmasked IRQ (P.I=0) is asserted, else 0."
  (declare (type m6502 cpu))
  (if (or (/= (m6502-rst cpu) 0)
          (/= (m6502-abort cpu) 0)
          (/= (m6502-nmi cpu) 0)
          (and (/= (m6502-irq cpu) 0) (= (logand (m6502-p cpu) #x04) 0)))
      1 0))

(defun m6502-sys-init (cpu)
  "Cold-boot initialisation into Emulation mode with RESET line asserted for next step."
  (declare (type m6502 cpu))
  (m6502-init-cpu cpu)
  (setf (m6502-e cpu) 1
        (m6502-pbr cpu) 0
        (m6502-dbr cpu) 0
        (m6502-d cpu) 0
        (m6502-s cpu) #x01FD
        (m6502-rst cpu) 1)
  nil)
