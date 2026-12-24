;;;; clio.lisp - 3DO CLIO ASIC: timers, interrupt controller (INT0/INT1 -> IRQ/FIQ) and VDL pointer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Mapped at $03400000-$034FFFFF (word-aligned 32-bit registers):
;;;;   +$0000  CLIO_REV     ($02020000)
;;;;   +$0028  VCNT         (current video scanline)
;;;;   +$0030  VDLPTR       (VDL list / framebuffer pointer)
;;;;   +$0034  DISPCTL      (bit 0 = display enable, bit 1 = VDL chain mode)
;;;;   +$0040  INT0_STAT    (read: status; write: set bits)
;;;;   +$0044  INT0_CLR     (write-1-to-clear INT0_STAT)
;;;;   +$0048  INT0_EN_SET  (read: INT0_EN; write: set enable bits)
;;;;   +$004C  INT0_EN_CLR  (write-1-to-clear INT0_EN)
;;;;   +$0060  INT1_STAT / +$0064 INT1_CLR / +$0068 INT1_EN_SET / +$006C INT1_EN_CLR
;;;;   +$0080  FIQ_EN       (INT0 bits routed to ARM FIQ line)
;;;;   +$0100-$017F  16 x 16-bit timers (T0..T15: counter at +$100+8i, reload at +$104+8i)
;;;;   +$0200  TMR_EN_SET / +$0204 TMR_EN_CLR / +$0208 TMR_REL_SET / +$020C TMR_REL_CLR
;;;;
;;;; INT0 bits:
;;;;   bit 0: V0 (VBlank start, line 240)
;;;;   bit 1: V1 (frame end, line 262 -> 0)
;;;;   bits 3,5,7,9,11,13,15,17: odd timers T1,T3,T5,T7,T9,T11,T13,T15 underflow

(in-package :sys.threedo)

(defconstant +clio-rev+ #x02020000)
(defconstant +int0-v0+ #x00000001)
(defconstant +int0-v1+ #x00000002)

(declaim (type u32 *clio-tmr-accum*)
         (type (simple-array u16 (16)) *clio-tcnt* *clio-trel*))

(defparameter *clio-tmr-accum* 0)
(defparameter *clio-tcnt* (make-array 16 :element-type 'u16 :initial-element 0))
(defparameter *clio-trel* (make-array 16 :element-type 'u16 :initial-element 0))

(defdevice clio :size #x10000)
(defdevreg clio rev     #x0000 :access :ro :read +clio-rev+)
(defdevreg clio vcnt    #x0028 :access :ro :read *scanline*)
(defdevreg clio vdlptr  #x0030 :var *clio-vdlptr* :write ((setq *vdl-head* v)))
(defdevreg clio dispctl #x0034 :var *clio-dispctl* :reset 1)
;; a set register is read back; its clear register is write-only
(defdevreg clio int0-stat   #x0040 :var *clio-int0*    :fields ((bits 0 32 :w1s)) :write ((clio-update-irq)))
(defdevreg clio int0-clr    #x0044 :place *clio-int0*  :access :wo :fields ((bits 0 32 :w1c)) :write ((clio-update-irq)))
(defdevreg clio int0-en     #x0048 :var *clio-int0-en* :fields ((bits 0 32 :w1s)) :write ((clio-update-irq)))
(defdevreg clio int0-en-clr #x004C :place *clio-int0-en* :access :wo :fields ((bits 0 32 :w1c)) :write ((clio-update-irq)))
(defdevreg clio int1-stat   #x0060 :var *clio-int1*    :fields ((bits 0 32 :w1s)) :write ((clio-update-irq)))
(defdevreg clio int1-clr    #x0064 :place *clio-int1*  :access :wo :fields ((bits 0 32 :w1c)) :write ((clio-update-irq)))
(defdevreg clio int1-en     #x0068 :var *clio-int1-en* :fields ((bits 0 32 :w1s)) :write ((clio-update-irq)))
(defdevreg clio int1-en-clr #x006C :place *clio-int1-en* :access :wo :fields ((bits 0 32 :w1c)) :write ((clio-update-irq)))
(defdevreg clio fiq-en      #x0080 :var *clio-fiq-en* :write ((clio-update-irq)))
(defdevreg clio tcnt (#x0100 :count 16 :stride 8) :place (aref *clio-tcnt* i) :keep #xFFFF)
(defdevreg clio trel (#x0104 :count 16 :stride 8) :place (aref *clio-trel* i) :keep #xFFFF)
(defdevreg clio tmr-en      #x0200 :var *clio-tmr-en*   :fields ((bits 0 16 :w1s)))
(defdevreg clio tmr-en-clr  #x0204 :place *clio-tmr-en* :access :wo :fields ((bits 0 16 :w1c)))
(defdevreg clio tmr-rel     #x0208 :var *clio-tmr-rel*  :fields ((bits 0 16 :w1s)))
(defdevreg clio tmr-rel-clr #x020C :place *clio-tmr-rel* :access :wo :fields ((bits 0 16 :w1c)))
(define-device-access clio :read clio-read32 :write clio-write32)

(defun clio-update-irq ()
  "drive the ARM60 IRQ and FIQ lines from CLIO INT0/INT1"
  (let* ((active0 (logand *clio-int0* *clio-int0-en*))
         (active1 (logand *clio-int1* *clio-int1-en*))
         (fiq (logand active0 *clio-fiq-en*))
         (irq0 (logand active0 (logxor *clio-fiq-en* #xFFFFFFFF))))
    (declare (type u32 active0 active1 fiq irq0))
    (setf (arm-fiq-line *cpu*) (if (/= fiq 0) 1 0)
          (arm-irq-line *cpu*) (if (or (/= irq0 0) (/= active1 0)) 1 0)))
  nil)

(defun clio-power-on ()
  (clio-registers-reset)
  (setq *clio-tmr-accum* 0)
  (dotimes (i 16)
    (setf (aref *clio-tcnt* i) 0
          (aref *clio-trel* i) 0))
  (clio-update-irq)
  nil)

(defun clio-raise-int0 (mask)
  (declare (type u32 mask))
  (setq *clio-int0* (logior *clio-int0* mask))
  (clio-update-irq)
  nil)

(defun clio-tick (cpu-cycles)
  "advance CLIO hardware timers (1 tick per 16 CPU cycles ~= 781 kHz)"
  (declare (type u32 cpu-cycles))
  (when (/= *clio-tmr-en* 0)
    (let ((acc (+ *clio-tmr-accum* cpu-cycles)))
      (declare (type u32 acc))
      (let ((ticks (ash acc -4)))
        (declare (type u32 ticks))
        (setq *clio-tmr-accum* (logand acc 15))
        (when (> ticks 0)
          (dotimes (i 16)
            (when (/= (logand (ash *clio-tmr-en* (- i)) 1) 0)
              (let ((c (aref *clio-tcnt* i)))
                (declare (type u16 c))
                (if (<= c ticks)
                    (progn
                      (if (/= (logand (ash *clio-tmr-rel* (- i)) 1) 0)
                          (setf (aref *clio-tcnt* i) (aref *clio-trel* i))
                          (progn
                            (setf (aref *clio-tcnt* i) 0)
                            (setq *clio-tmr-en* (logand *clio-tmr-en* (logxor (ash 1 i) #xFFFFFFFF)))))
                      ;; Odd timers 1..15 raise INT0 bits 3,5,...,17
                      (when (= (logand i 1) 1)
                        (clio-raise-int0 (ash 1 (+ i 2)))))
                    (setf (aref *clio-tcnt* i) (wrap 16 (- c ticks)))))))))))
  nil)
