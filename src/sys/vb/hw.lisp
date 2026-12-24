;;;; hw.lisp - Virtual Boy 5-source IRQ mux, hardware timer, wait control and dual-D-pad gamepad.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :sys.vb)

;;; ---------------------------------------------------------------------------
;;; Interrupt controller (bit 0=input, 1=timer, 2=exp, 3=comm, 4=vip)
;;; ---------------------------------------------------------------------------

(defun vb-irq-set (src val)
  (declare (type u8 src val))
  (if (/= val 0)
      (setq *irq-pend* (logior *irq-pend* (ash 1 src)))
      (setq *irq-pend* (logandc2 *irq-pend* (ash 1 src))))
  nil)

(defun vb-pending-irq-level ()
  (cond ((logbitp 4 *irq-pend*) 4)
        ((logbitp 3 *irq-pend*) 3)
        ((logbitp 2 *irq-pend*) 2)
        ((logbitp 1 *irq-pend*) 1)
        ((logbitp 0 *irq-pend*) 0)
        (t #xFF)))

;;; ---------------------------------------------------------------------------
;;; The registers: a byte each, at every fourth address (what lies between reads 0)
;;; ---------------------------------------------------------------------------

(declaim (type u16 *tmr-reload* *tmr-count*) (type u8 *tmr-zstat*))
(defparameter *tmr-reload* 0)
(defparameter *tmr-count* 0)
(defparameter *tmr-zstat* 0 "1: the timer reached 0")

(defdevice hw :size #x100 :width 8)
(defdevreg hw pad-low     #x10 :var *pad-sdlr* :access :ro :reset 2)
(defdevreg hw pad-high    #x14 :var *pad-sdhr* :access :ro)
(defdevreg hw count-low   #x18 :access :ro :place (ldb (byte 8 0) *tmr-count*))
(defdevreg hw reload-low  #x18 :access :wo :place (ldb (byte 8 0) *tmr-reload*) :write ((setq *tmr-count* *tmr-reload*)))
(defdevreg hw count-high  #x1C :access :ro :place (ldb (byte 8 8) *tmr-count*))
(defdevreg hw reload-high #x1C :access :wo :place (ldb (byte 8 8) *tmr-reload*) :write ((setq *tmr-count* *tmr-reload*)))
(defdevreg hw timer       #x20 :var *tmr-ctrl* :ones #xE0
  :fields ((enable 0) (zero 1 1 :is (if (/= *tmr-zstat* 0) 1 0)) (zero-clear 2 1 :act ((setq *tmr-zstat* 0))) (irq 3) (fast 4))
  :write ((when (and (not (logbitp 0 old)) (logbitp 0 v)) (sched-in +ev-timer+ (timer-period)))
          (timer-update-irq)))
(defdevreg hw wait        #x24 :var *wcr* :keep #x03 :ones #xFC)
(defdevreg hw pad-control #x28 :var *pad-scr* :keep #xB1 :ones #x4C
  :write ((when (/= 0 (logand v #x84)) (pad-latch))))
(define-device-access hw :read hw-read8 :write hw-write8)

;;; ---------------------------------------------------------------------------
;;; Timer helpers
;;; ---------------------------------------------------------------------------

(defun timer-period ()
  (if (logbitp 4 *tmr-ctrl*) 400 2000))

(defun timer-update-irq ()
  (vb-irq-set 1 (if (and (/= *tmr-zstat* 0) (logbitp 3 *tmr-ctrl*)) 1 0))
  nil)

(defun timer-event ()
  (when (logbitp 0 *tmr-ctrl*)
    (when (> *tmr-count* 0)
      (setq *tmr-count* (- *tmr-count* 1)))
    (when (= *tmr-count* 0)
      (setq *tmr-zstat* 1)
      (setq *tmr-count* *tmr-reload*)
      (timer-update-irq))
    (sched-in +ev-timer+ (timer-period)))
  nil)

;;; ---------------------------------------------------------------------------
;;; Gamepad HID mapping
;;; ---------------------------------------------------------------------------

(defhid-pad vb-pad
  (b       :button :place (30 10)   :bit 13)
  (a       :button :place (40 0)    :bit 14)
  (select  :button :place (-10 10)  :bit 3  :role :select)
  (start   :button :place (10 10)   :bit 4  :role :start)
  (up      :button :place (-30 -10) :bit 5)
  (down    :button :place (-30 10)  :bit 6)
  (left    :button :place (-40 0)   :bit 7)
  (right   :button :place (-20 0)   :bit 8)
  (l       :button :place (-30 -30) :bit 11)
  (r       :button :place (30 -30)  :bit 12)
  (rup     :button :place (15 10)  :bit 10)
  (rdown   :button :place (15 30)  :bit 0)
  (rleft   :button :place (5 20)   :bit 2)
  (rright  :button :place (25 20)  :bit 9))

(defun pad-latch ()
  (let ((s (host-hid-sample 0)))
    (declare (type u64 s))
    (let ((w (logior (hid-pad-buttons vb-pad s 0) 2)))
      (declare (type u32 w))
      (setq *pad-sdlr* (logand w #xFF))
      (setq *pad-sdhr* (logand (ash w -8) #xFF))))
  nil)

(defun hw-reset ()
  (hw-registers-reset)
  (setq *tmr-reload* 0 *tmr-count* 0 *tmr-zstat* 0)
  (vb-irq-set 1 0)
  nil)
