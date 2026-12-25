;;;; sp804.lisp - ARM Dual-Timer Module (SP804).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [SP804] (ARM Dual-Timer Module (SP804) Technical Reference Manual,
;;;; ARM DDI 0271D, Chapter 3):
;;;;   Timer 1 at 000h, Timer 2 at 020h (stride 20h):
;;;;     +00h  TimerXLoad     (RW) reload value; writing immediately reloads TimerXValue
;;;;     +04h  TimerXValue    (RO) current countdown value (resets to FFFFFFFFh)
;;;;     +08h  TimerXControl  (RW) reset 20h (IntEnable=1):
;;;;                            bit 7 TimerEn, 6 TimerMode (0 free-running, 1 periodic),
;;;;                            5 IntEnable, 3:2 TimerPre (00 /1, 01 /16, 10 /256),
;;;;                            1 TimerSize (0 16-bit, 1 32-bit), 0 OneShot
;;;;     +0Ch  TimerXIntClr   (WO) any write clears TimerXRIS
;;;;     +10h  TimerXRIS      (RO) bit 0 raw interrupt status
;;;;     +14h  TimerXMIS      (RO) bit 0 masked interrupt status (RIS & IntEnable)
;;;;     +18h  TimerXBGLoad   (RW) background load (updates Load without reloading Value)
;;;;   F00h    TimerITCR      (RW) integration test control (bit 0)
;;;;   F04h    TimerITOP      (WO) integration test output set (bits 1:0)
;;;;   FE0h..FECh  PERIPHID   (RO) 04h, 18h, 14h, 00h
;;;;   FF0h..FFCh  PCELLID    (RO) 0Dh, F0h, 05h, B1h
;;;;
;;;; DEV-IRQ bit 0 = Timer 1 MIS (TIMINT1), bit 1 = Timer 2 MIS (TIMINT2).

(in-package :dev.timer.sp804)

(defconstant +sp804-timers+ 2)
(defconstant +rf-prescale+ 0)

(defstruct (sp804 (:include dev) (:conc-name sp804-))
  (load (make-array +sp804-timers+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (2)))
  (val (make-array +sp804-timers+ :element-type 'u32 :initial-element #xFFFFFFFF)
   :type (simple-array u32 (2)))
  (ctrl (make-array +sp804-timers+ :element-type 'u32 :initial-element #x20)
   :type (simple-array u32 (2)))
  (ris (make-array +sp804-timers+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (2)))
  (prescale (make-array +sp804-timers+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (2)))
  (halted (make-array +sp804-timers+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (2)))
  (itcr 0 :type u32))

(defun sp804-mask (s idx)
  (declare (type sp804 s) (type u32 idx))
  (if (logbitp 1 (aref (sp804-ctrl s) idx)) #xFFFFFFFF #xFFFF))

(defun sp804-mis (s idx)
  (declare (type sp804 s) (type u32 idx))
  (if (and (/= (aref (sp804-ris s) idx) 0) (logbitp 5 (aref (sp804-ctrl s) idx))) 1 0))

(defun sp804-update (s)
  (declare (type sp804 s))
  (setf (dev-irq s) (logior (sp804-mis s 0) (ash (sp804-mis s 1) 1)))
  nil)

(defun sp804-div (s idx)
  (declare (type sp804 s) (type u32 idx))
  (let ((pre (ldb (byte 2 2) (aref (sp804-ctrl s) idx))))
    (declare (type u32 pre))
    (cond ((= pre 0) 1)
          ((= pre 1) 16)
          ((= pre 2) 256)
          (t 1))))

(defun sp804-write-load (s idx written mask)
  (declare (type sp804 s) (type u32 idx written mask))
  (let ((v (dev-merge (aref (sp804-load s) idx) written mask)))
    (declare (type u32 v))
    (setf (aref (sp804-load s) idx) v
          (aref (sp804-val s) idx) (logand v (sp804-mask s idx))
          (aref (sp804-prescale s) idx) 0
          (aref (sp804-halted s) idx) 0))
  nil)

(defun sp804-write-bgload (s idx written mask)
  (declare (type sp804 s) (type u32 idx written mask))
  (setf (aref (sp804-load s) idx) (dev-merge (aref (sp804-load s) idx) written mask))
  nil)

(defun sp804-write-ctrl (s idx written mask)
  (declare (type sp804 s) (type u32 idx written mask))
  (let* ((old (aref (sp804-ctrl s) idx))
         (v (logand (dev-merge old written mask) #xEF)))
    (declare (type u32 old v))
    (when (= (ldb (byte 2 2) v) 3)
      (dev-refuse s +rf-prescale+ "sp804: undefined prescaler encoding 11 on timer " (udec idx)))
    (setf (aref (sp804-ctrl s) idx) v)
    (when (and (not (logbitp 7 old)) (logbitp 7 v))
      (setf (aref (sp804-halted s) idx) 0
            (aref (sp804-prescale s) idx) 0))
    (sp804-update s))
  nil)

(defdevice sp804 :size #x1000 :width 32 :order :le :lanes t :state (sp804 s :declared t))

(defdevreg sp804 load    (#x000 :count 2 :stride #x20) :keep 0
  :read (aref (sp804-load s) i) :write ((sp804-write-load s i written mask)))
(defdevreg sp804 value   (#x004 :count 2 :stride #x20) :access :ro :moves t
  :read (logand (aref (sp804-val s) i) (sp804-mask s i)))
(defdevreg sp804 control (#x008 :count 2 :stride #x20) :keep 0
  :read (aref (sp804-ctrl s) i) :write ((sp804-write-ctrl s i written mask)))
(defdevreg sp804 intclr  (#x00C :count 2 :stride #x20) :access :wo :keep 0
  :write ((setf (aref (sp804-ris s) i) 0) (sp804-update s)))
(defdevreg sp804 ris     (#x010 :count 2 :stride #x20) :access :ro :read (aref (sp804-ris s) i))
(defdevreg sp804 mis     (#x014 :count 2 :stride #x20) :access :ro :read (sp804-mis s i))
(defdevreg sp804 bgload  (#x018 :count 2 :stride #x20) :keep 0
  :read (aref (sp804-load s) i) :write ((sp804-write-bgload s i written mask)))
(defdevreg sp804 itcr    #xF00 :place (sp804-itcr s) :reset 0 :keep 1)
(defdevreg sp804 itop    #xF04 :access :wo :keep 0)
;; PrimeCell Identification Registers ([SP804] Table 3-1)
(defdevreg sp804 periph-id0 #xFE0 :access :ro :read #x04)
(defdevreg sp804 periph-id1 #xFE4 :access :ro :read #x18)
(defdevreg sp804 periph-id2 #xFE8 :access :ro :read #x14)
(defdevreg sp804 periph-id3 #xFEC :access :ro :read #x00)
(defdevreg sp804 pcell-id0  #xFF0 :access :ro :read #x0D)
(defdevreg sp804 pcell-id1  #xFF4 :access :ro :read #xF0)
(defdevreg sp804 pcell-id2  #xFF8 :access :ro :read #x05)
(defdevreg sp804 pcell-id3  #xFFC :access :ro :read #xB1)

(define-device-access sp804)

(defun sp804-reset (s)
  (declare (type sp804 s))
  (dev-reset s)
  (sp804-registers-reset s)
  (dotimes (i +sp804-timers+)
    (setf (aref (sp804-load s) i) 0
          (aref (sp804-val s) i) #xFFFFFFFF
          (aref (sp804-ctrl s) i) #x20
          (aref (sp804-ris s) i) 0
          (aref (sp804-prescale s) i) 0
          (aref (sp804-halted s) i) 0))
  nil)

(defun sp804-tick-timer (s idx cycles)
  "Advance timer IDX (0 or 1) by CYCLES of its input clock."
  (declare (type sp804 s) (type u32 idx cycles))
  (when (and (< idx +sp804-timers+) (> cycles 0))
    (let ((ctrl (aref (sp804-ctrl s) idx)))
      (declare (type u32 ctrl))
      (when (and (logbitp 7 ctrl) (= (aref (sp804-halted s) idx) 0))
        (let* ((div (sp804-div s idx))
               (acc (+ (aref (sp804-prescale s) idx) cycles))
               (steps (floor acc div)))
          (declare (type u32 div) (type u64 acc steps))
          (setf (aref (sp804-prescale s) idx) (wrap 32 (mod acc div)))
          (when (> steps 0)
            (let* ((mask (sp804-mask s idx))
                   (cur (logand (aref (sp804-val s) idx) mask))
                   (reload (if (logbitp 6 ctrl) (logand (aref (sp804-load s) idx) mask) mask))
                   (oneshot (logbitp 0 ctrl))
                   (left steps))
              (declare (type u32 mask cur reload) (type u64 left))
              (when (= cur 0)
                (if oneshot
                    (progn
                      (setf (aref (sp804-ris s) idx) 1
                            (aref (sp804-val s) idx) 0
                            (aref (sp804-halted s) idx) 1)
                      (setq left 0))
                    (if (= reload 0)
                        (progn
                          (setf (aref (sp804-ris s) idx) 1
                                (aref (sp804-val s) idx) 0)
                          (setq left 0))
                        (setq cur reload left (- left 1)))))
              (when (> left 0)
                (if (> cur left)
                    (setf (aref (sp804-val s) idx) (wrap 32 (- cur left)))
                    (progn
                      (setf (aref (sp804-ris s) idx) 1)
                      (if oneshot
                          (setf (aref (sp804-val s) idx) 0
                                (aref (sp804-halted s) idx) 1)
                          (if (= reload 0)
                              (setf (aref (sp804-val s) idx) 0)
                              (let* ((rem (- left cur))
                                     (period (+ reload 1))
                                     (m (mod rem period)))
                                (declare (type u64 rem period m))
                                (setf (aref (sp804-val s) idx)
                                      (wrap 32 (if (= m 0) 0 (- period m))))))))))
              (sp804-update s)))))))
  nil)

(defun sp804-tick (s cycles)
  "Advance both SP804 timers by CYCLES."
  (declare (type sp804 s) (type u32 cycles))
  (sp804-tick-timer s 0 cycles)
  (sp804-tick-timer s 1 cycles)
  nil)

(defun sp804-irq (s idx)
  "1 if timer IDX's masked interrupt (TIMINT1/TIMINT2) is asserted, else 0."
  (declare (type sp804 s) (type u32 idx))
  (if (< idx +sp804-timers+) (sp804-mis s idx) 0))

(defun sp804-combined-irq (s)
  "1 if either timer's masked interrupt (TIMINTC) is asserted, else 0."
  (declare (type sp804 s))
  (if (/= (dev-irq s) 0) 1 0))
