;;;; bus.lisp - Texas Instruments TMS9900 memory and CRU bit I/O bus callbacks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Machines redefine these notinline callbacks to wire 16-bit big-endian memory
;;;; and the 4096-bit Communications Register Unit (CRU) serial I/O space.
;;;; Defaults use core's flat guest memory and a 512-byte CRU bit array for ISA tests.

(in-package :isa.tms9900)

(declaim (type (simple-array u8 (512)) *tms9900-cru-bits*))
(defparameter *tms9900-cru-bits*
  (make-array 512 :element-type 'u8 :initial-element 0))

;;; TMS99000 Macrostore 64 KiB private ROM/RAM space (used when ms-active=1)
(declaim (type (simple-array u8 (65536)) *tms9900-macrostore*))
(defparameter *tms9900-macrostore*
  (make-array 65536 :element-type 'u8 :initial-element 0))

(declaim (notinline tms9900-read8 tms9900-write8 tms9900-read16 tms9900-write16
                    tms9900-cru-read tms9900-cru-write
                    tms9900-ms-read8 tms9900-ms-write8
                    tms9900-phys-read8 tms9900-phys-write8))

(defun tms9900-phys-read8 (pa)
  "Read 8-bit byte from 24-bit TIM99610 physical address PA."
  (declare (type u32 pa))
  (mem-read 8 (logand pa #xFFFFFF)))

(defun tms9900-phys-write8 (pa v)
  "Write 8-bit byte V to 24-bit TIM99610 physical address PA."
  (declare (type u32 pa) (type u8 v))
  (mem-write 8 (logand pa #xFFFFFF) v)
  nil)

(defun tms9900-ms-read8 (addr)
  "Read 8-bit byte from TMS99000 Macrostore address space (64 KiB)."
  (declare (type u32 addr))
  (aref *tms9900-macrostore* (logand addr #xFFFF)))

(defun tms9900-ms-write8 (addr v)
  "Write 8-bit byte V to TMS99000 Macrostore address space (64 KiB)."
  (declare (type u32 addr) (type u8 v))
  (setf (aref *tms9900-macrostore* (logand addr #xFFFF)) v)
  nil)

(defun tms9900-read8 (a)
  (declare (type u32 a))
  (mem-read 8 (logand a #xFFFF)))

(defun tms9900-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (mem-write 8 (logand a #xFFFF) v)
  nil)

(defun tms9900-read16 (a)
  (declare (type u32 a))
  (let ((ea (logand a #xFFFE)))
    (declare (type u32 ea))
    (logior (ash (tms9900-read8 ea) 8)
            (tms9900-read8 (+ ea 1)))))

(defun tms9900-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (let ((ea (logand a #xFFFE)))
    (declare (type u32 ea))
    (tms9900-write8 ea (logand (ash v -8) #xFF))
    (tms9900-write8 (+ ea 1) (logand v #xFF)))
  nil)

(defun tms9900-cru-read (bit-addr)
  "read 1 bit from CRU bit address BIT-ADDR (0..4095)"
  (declare (type u32 bit-addr))
  (let* ((b (logand bit-addr #xFFF))
         (idx (ash b -3))
         (sh (logand b 7)))
    (declare (type u32 b idx sh))
    (logand (ash (aref *tms9900-cru-bits* idx) (- sh)) 1)))

(defun tms9900-cru-write (bit-addr val)
  "write 1 bit (0 or 1) to CRU bit address BIT-ADDR (0..4095)"
  (declare (type u32 bit-addr) (type u8 val))
  (let* ((b (logand bit-addr #xFFF))
         (idx (ash b -3))
         (mask (ash 1 (logand b 7)))
         (cur (aref *tms9900-cru-bits* idx)))
    (declare (type u32 b idx mask cur))
    (setf (aref *tms9900-cru-bits* idx)
          (if (/= (logand val 1) 0)
              (logior cur mask)
              (logand cur (logxor mask #xFF)))))
  nil)
