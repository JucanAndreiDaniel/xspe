;;;; i8255.lisp - Intel 8255A Programmable Peripheral Interface (PPI).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared parallel I/O chip used by MSX (slot banking + keyboard + beeper),
;;;; Amstrad CPC, SG-1000/SC-3000, IBM PC/XT, PC-88/98 and hundreds of classic
;;;; arcade boards. Ports:
;;;;   0 = Port A, 1 = Port B, 2 = Port C (lo bits 3..0, hi bits 7..4), 3 = Control.
;;;; Control word:
;;;;   bit 7 = 1: Mode set (bit 4 = A in, bit 3 = C-hi in, bit 1 = B in, bit 0 = C-lo in)
;;;;   bit 7 = 0: Bit Set/Reset on Port C (bits 3..1 = bit index 0..7, bit 0 = value 0/1)

(in-package :dev.io.i8255)

(declaim (type u8 *ppi-a* *ppi-b* *ppi-c* *ppi-ctrl* *ppi-a-in* *ppi-b-in* *ppi-c-in*))

(defparameter *ppi-a* 0)
(defparameter *ppi-b* 0)
(defparameter *ppi-c* 0)
(defparameter *ppi-ctrl* #x9B)          ; power-on default: all ports input (Mode 0)
(defparameter *ppi-a-in* #xFF)
(defparameter *ppi-b-in* #xFF)
(defparameter *ppi-c-in* #xFF)

(defun ppi-reset ()
  "reset 8255A to power-on state (all ports input, latches cleared)"
  (setq *ppi-a* 0 *ppi-b* 0 *ppi-c* 0 *ppi-ctrl* #x9B
        *ppi-a-in* #xFF *ppi-b-in* #xFF *ppi-c-in* #xFF)
  nil)

(defun ppi-set-in (port v)
  "drive external input pins on PORT (0=A, 1=B, 2=C)"
  (declare (type u8 port v))
  (case (logand port 3)
    (0 (setq *ppi-a-in* v))
    (1 (setq *ppi-b-in* v))
    (2 (setq *ppi-c-in* v))
    (t nil))
  nil)

(defun ppi-out-a () *ppi-a*)
(defun ppi-out-b () *ppi-b*)
(defun ppi-out-c () *ppi-c*)

;; ports A, B, C and the control word; a port that the control word makes an input reads its pins
(defdevice i8255 :size 4 :width 8)
(defdevreg i8255 port-a 0 :place *ppi-a* :read (if (logbitp 4 *ppi-ctrl*) *ppi-a-in* *ppi-a*))
(defdevreg i8255 port-b 1 :place *ppi-b* :read (if (logbitp 1 *ppi-ctrl*) *ppi-b-in* *ppi-b*))
(defdevreg i8255 port-c 2 :place *ppi-c*        ; bits 3 and 0: the upper and the lower half are inputs
  :read (logior (if (logbitp 3 *ppi-ctrl*) (logand *ppi-c-in* #xF0) (logand *ppi-c* #xF0))
                (if (logbitp 0 *ppi-ctrl*) (logand *ppi-c-in* #x0F) (logand *ppi-c* #x0F))))
(defdevreg i8255 control 3 :access :ro :place *ppi-ctrl*)
;; bit 7 set: a mode word, which clears the three latches; clear: bits 3..1 pick a bit of port C, bit 0 is its value
(defdevreg i8255 command 3 :access :wo :keep 0
  :write ((if (logbitp 7 v)
              (setq *ppi-ctrl* v *ppi-a* 0 *ppi-b* 0 *ppi-c* 0)
              (let ((bit (logand (ash v -1) 7)))
                (declare (type u8 bit))
                (if (logbitp 0 v)
                    (setq *ppi-c* (logior *ppi-c* (ash 1 bit)))
                    (setq *ppi-c* (logand *ppi-c* (logxor #xFF (ash 1 bit)))))))))
(define-device-access i8255 :read ppi-read :write ppi-write)
