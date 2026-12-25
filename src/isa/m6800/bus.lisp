;;;; bus.lisp - Motorola MC6800/MC6801/MC6803 16-bit memory-mapped bus interface.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A machine defines m6800-bus-read8 and m6800-bus-write8 again (notinline)
;;;; to map the 64 KiB address space to internal ports/RAM/timers, external RAM,
;;;; ROM, video and sound latches. The default uses core's flat guest memory.

(in-package :isa.m6800)

(defbus m6800-bus m6800 :order :be :addr-width 16 :sizes (8) :addr-mask #xFFFF)

;;; ---- Internal Timer/SCI IRQ Sync & Internal I/O Page (#x0000..#x001F) ------

(defun m6800-update-internal-irqs (cpu)
  "Recompute MC6801/MC6803/HD6303 internal interrupt lines (ICF, OCF, TOF, SCI) from TCSR/TRCSR."
  (declare (type m6800 cpu))
  (let ((tcsr (m6800-tcsr cpu))
        (trcsr (m6800-trcsr cpu)))
    (declare (type u8 tcsr trcsr))
    (setf (m6800-icf cpu) (if (and (/= (logand tcsr +tcsr-icf+) 0) (/= (logand tcsr +tcsr-eici+) 0)) 1 0)
          (m6800-ocf cpu) (if (and (/= (logand tcsr +tcsr-ocf+) 0) (/= (logand tcsr +tcsr-eoci+) 0)) 1 0)
          (m6800-tof cpu) (if (and (/= (logand tcsr +tcsr-tof+) 0) (/= (logand tcsr +tcsr-etoi+) 0)) 1 0)
          (m6800-sci cpu) (if (or (and (/= (logand trcsr (logior +trcsr-rdrf+ +trcsr-orfe+)) 0)
                                       (/= (logand trcsr +trcsr-rie+) 0))
                                  (and (/= (logand trcsr +trcsr-tdre+) 0)
                                       (/= (logand trcsr +trcsr-tie+) 0)))
                              1 0)))
  nil)

(defun m6800-io-read (cpu addr)
  "Read MC6801/MC6803/HD6303 internal I/O register at ADDR (#x00..#x1F).
Reading TCSR with TOF=1 followed by reading FRCH (#x09) clears TOF per MC6801 spec."
  (declare (type m6800 cpu) (type u8 addr))
  (let ((a (logand addr #x1F)))
    (case a
      (#x08 (let ((v (m6800-tcsr cpu)))
              (declare (type u8 v))
              (when (/= (logand v +tcsr-tof+) 0)
                (setf (m6800-tcsr-tof-armed cpu) 1))
              v))
      (#x09 (when (/= (m6800-tcsr-tof-armed cpu) 0)
              (setf (m6800-tcsr-tof-armed cpu) 0
                    (m6800-tcsr cpu) (logandc2 (m6800-tcsr cpu) +tcsr-tof+))
              (m6800-update-internal-irqs cpu))
            (bit-field (m6800-frc cpu) 8 8))
      (#x0A (bit-field (m6800-frc cpu) 0 8))
      (#x0B (bit-field (m6800-ocr cpu) 8 8))
      (#x0C (bit-field (m6800-ocr cpu) 0 8))
      (#x0D (setf (m6800-tcsr cpu) (logandc2 (m6800-tcsr cpu) +tcsr-icf+))
            (m6800-update-internal-irqs cpu)
            (bit-field (m6800-icr cpu) 8 8))
      (#x0E (bit-field (m6800-icr cpu) 0 8))
      (#x10 (m6800-rmcr cpu))
      (#x11 (m6800-trcsr cpu))
      (#x12 (setf (m6800-trcsr cpu) (logandc2 (m6800-trcsr cpu) (logior +trcsr-rdrf+ +trcsr-orfe+)))
            (m6800-update-internal-irqs cpu)
            (m6800-rdr cpu))
      (#x13 (m6800-tdr cpu))
      (#x14 (m6800-ramcr cpu))
      (t    (aref (m6800-io-regs cpu) a)))))

(defun m6800-io-write (cpu addr val)
  "Write MC6801/MC6803/HD6303 internal I/O register at ADDR (#x00..#x1F)."
  (declare (type m6800 cpu) (type u8 addr val))
  (let ((a (logand addr #x1F)))
    (case a
      (#x08 (setf (m6800-tcsr cpu) (logior (logand (m6800-tcsr cpu) #xE0) (logand val #x1F)))
            (m6800-update-internal-irqs cpu))
      (#x09 (setf (m6800-frc cpu) #xFFF8)) ; Writing FRCH resets counter to #xFFF8 per MC6801 spec
      (#x0A nil)
      (#x0B (setf (m6800-ocr cpu) (logior (ash val 8) (logand (m6800-ocr cpu) #x00FF))
                  (m6800-tcsr cpu) (logandc2 (m6800-tcsr cpu) +tcsr-ocf+))
            (m6800-update-internal-irqs cpu))
      (#x0C (setf (m6800-ocr cpu) (logior (logand (m6800-ocr cpu) #xFF00) val)
                  (m6800-tcsr cpu) (logandc2 (m6800-tcsr cpu) +tcsr-ocf+))
            (m6800-update-internal-irqs cpu))
      (#x10 (setf (m6800-rmcr cpu) (logand val #x0F)))
      (#x11 (setf (m6800-trcsr cpu) (logior (logand (m6800-trcsr cpu) #xE0) (logand val #x1F)))
            (m6800-update-internal-irqs cpu))
      (#x13 (setf (m6800-tdr cpu) val))
      (#x14 (setf (m6800-ramcr cpu) (logior (logand val #xC0) #x3F)))
      (t    (setf (aref (m6800-io-regs cpu) a) val))))
  nil)
