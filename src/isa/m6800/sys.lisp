;;;; sys.lisp - MC6801/MC6803/HD6303 internal I/O page, 16-bit timer, SCI, HD6303 TRAP and system step.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Motorola MC6801/MC6803 Reference Manual & Hitachi HD6303 Handbook:
;;;;   - Interrupt priority (highest to lowest):
;;;;       RESET (#xFFFE) > TRAP (#xFFEE, HD6303) > NMI (#xFFFC) > SWI (#xFFFA) >
;;;;       IRQ1 (#xFFF8) > ICF (#xFFF6) > OCF (#xFFF4) > TOF (#xFFF2) > SCI (#xFFF0).
;;;;   - Internal I/O registers (#x0000..#x001F):
;;;;       #x08 TCSR  (ICF/OCF/TOF/EICI/EOCI/ETOI/IEDG/OLVL)
;;;;       #x09 FRCH, #x0A FRCL (16-bit Free-Running Counter)
;;;;       #x0B OCRH, #x0C OCRL (16-bit Output Compare Register)
;;;;       #x0D ICRH, #x0E ICRL (16-bit Input Capture Register)
;;;;       #x10 RMCR, #x11 TRCSR, #x12 RDR, #x13 TDR, #x14 RAMCR.
;;;;   - HD6303 TRAP (#xFFEE) pushes full 7-byte frame (PC/X/A/B/CC), sets CC.I=1, jumps to #xFFEE.

(in-package :isa.m6800)

;;; ---- Internal Timer & SCI Helpers (I/O page & IRQ sync live in bus.lisp) ---

(defun m6800-timer-tick (cpu ticks)
  "Advance MC6801/MC6803/HD6303 16-bit Free-Running Counter by TICKS cycles, latching OCF/TOF."
  (declare (type m6800 cpu) (type u32 ticks))
  (let* ((old (m6800-frc cpu))
         (ocr (m6800-ocr cpu))
         (sum (+ old ticks))
         (new (wrap 16 sum))
         (tcsr (m6800-tcsr cpu)))
    (declare (type u16 old ocr new) (type u32 sum) (type u8 tcsr))
    ;; Output Compare match when OCR falls in (old, old+ticks] modulo 65536
    (let ((dist (wrap 16 (- ocr old))))
      (declare (type u16 dist))
      (when (and (> ticks 0) (> dist 0) (<= dist ticks))
        (setq tcsr (logior tcsr +tcsr-ocf+))))
    ;; Timer Overflow when counter wraps past #xFFFF -> #x0000
    (when (>= sum #x10000)
      (setq tcsr (logior tcsr +tcsr-tof+)))
    (setf (m6800-frc cpu) new
          (m6800-tcsr cpu) tcsr)
    (m6800-update-internal-irqs cpu))
  nil)

(defun m6800-timer-capture (cpu)
  "Latch current Free-Running Counter into ICR and assert ICF flag in TCSR."
  (declare (type m6800 cpu))
  (setf (m6800-icr cpu) (m6800-frc cpu)
        (m6800-tcsr cpu) (logior (m6800-tcsr cpu) +tcsr-icf+))
  (m6800-update-internal-irqs cpu)
  nil)

(defun m6800-sci-rx (cpu byte)
  "Deliver received serial BYTE to SCI RDR and assert RDRF (or ORFE on overrun)."
  (declare (type m6800 cpu) (type u8 byte))
  (let ((trcsr (m6800-trcsr cpu)))
    (when (/= (logand trcsr +trcsr-re+) 0)
      (if (/= (logand trcsr +trcsr-rdrf+) 0)
          (setq trcsr (logior trcsr +trcsr-orfe+))
          (setq trcsr (logior trcsr +trcsr-rdrf+)))
      (setf (m6800-rdr cpu) byte
            (m6800-trcsr cpu) trcsr)
      (m6800-update-internal-irqs cpu)))
  nil)

;;; ---- HD6303 TRAP, External IRQ/NMI Helpers & System Mode Step/Run ----------

(defun m6800-raise-irq (cpu)
  (declare (type m6800 cpu))
  (setf (m6800-irq cpu) 1) nil)

(defun m6800-clear-irq (cpu)
  (declare (type m6800 cpu))
  (setf (m6800-irq cpu) 0) nil)

(defun m6800-raise-nmi (cpu)
  (declare (type m6800 cpu))
  (setf (m6800-nmi cpu) 1) nil)

(defun m6800-clear-nmi (cpu)
  (declare (type m6800 cpu))
  (setf (m6800-nmi cpu) 0) nil)

(defun m6800-take-trap (cpu)
  "Take HD6303 TRAP exception (#xFFEE): push 7-byte frame, mask CC.I, load PC from #xFFEE."
  (declare (type m6800 cpu))
  (setf (m6800-slp cpu) 0)
  (m6800-take-vector cpu +vec-trap+ 12)
  nil)

(defun m6800-reset-sys (cpu)
  "Reset MC6801/MC6803/HD6303 into full system mode (internal timer/SCI + HD6303 #xFFEE trap)."
  (declare (type m6800 cpu))
  (m6800-reset cpu)
  (dotimes (i 32) (setf (aref (m6800-io-regs cpu) i) 0))
  (setf (m6800-slp cpu) 0
        (m6800-tcsr cpu) 0
        (m6800-tcsr-tof-armed cpu) 0
        (m6800-frc cpu) 0
        (m6800-ocr cpu) #xFFFF
        (m6800-icr cpu) 0
        (m6800-rmcr cpu) 0
        (m6800-trcsr cpu) +trcsr-tdre+
        (m6800-rdr cpu) 0
        (m6800-tdr cpu) 0
        (m6800-ramcr cpu) #xC0
        (m6800-sys-mode cpu) 1)
  nil)

(defun m6800-step-sys (cpu)
  "Execute one MC6801/MC6803/HD6303 system-mode step and tick the internal 16-bit timer."
  (declare (type m6800 cpu))
  (setf (m6800-sys-mode cpu) 1)
  (let ((before (m6800-cycles cpu)))
    (declare (type u64 before))
    (m6800-step cpu)
    (let ((dt (wrap 32 (- (m6800-cycles cpu) before))))
      (when (> dt 0)
        (m6800-timer-tick cpu dt))))
  nil)

(define-isa-run-loop m6800-run-sys :state m6800 :step m6800-step-sys :max-type u32 :until (/= (m6800-exc cpu) 0) :return :nil)
