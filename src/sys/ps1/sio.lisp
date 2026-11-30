;;;; sio.lisp - SIO0: the controller and memory card ports at 1F801040h.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "Serial Interfaces (SIO)" and "Controllers and Memory Cards":
;;;; DR (1F801040h) sends and receives a byte at once, SR (44h) its status,
;;;; MR (48h) the mode, CR (4Ah) the control (bit 1 DTR, the selected port's
;;;; /CS; bit 13 the port; bit 4 acknowledges SR.9; bit 6 resets; bit 12
;;;; the DSR, ie /ACK, interrupt), BR (4Eh) the baud reload. A byte takes
;;;; 8 x BR cycles (MUL1); the device's answer is then in the RX FIFO, and
;;;; when the device acknowledges it (/ACK low, SR.7) a little later IRQ7
;;;; rises (with CR.12).
;;;;
;;;; Port 1 holds a digital pad ("Controllers - Communication Sequence":
;;;; 01h -> Hi-Z, 42h -> ID 41h, 00h -> 5Ah, 00h -> switches 0-7, 00h ->
;;;; switches 8-15, each acknowledged but the last), its buttons from the
;;;; platform (host-pad-state, active low on the wire). Address 81h selects
;;;; the port's memory card when one is inserted (card.lisp); port 2 has no
;;;; pad; nothing there: no acknowledgement, FFh.

(in-package :sys.ps1)

(declaim (type u32 *sio-ctrl* *sio-mode* *sio-baud* *sio-stat* *sio-rx* *sio-tx* *sio-step* *sio-dev*
               *sio-ack* *sio-rx-full*)
         (type u64 *sio-done-at* *sio-ack-at*))
(defparameter *sio-ctrl* 0)
(defparameter *sio-mode* 0)
(defparameter *sio-baud* #x88)
(defparameter *sio-stat* 5)            ; bits 3, 9 (sticky); 0 and 2 computed
(defparameter *sio-rx* #xFF)
(defparameter *sio-rx-full* 0)
(defparameter *sio-tx* 0)               ; the byte being sent
(defparameter *sio-step* 0)             ; the byte number in the device's sequence
(defparameter *sio-dev* 0)              ; 0 none selected yet, 1 the pad, 2 nothing (no ack)
(defparameter *sio-ack* 0)              ; 1: the device acknowledges the byte being sent
(defparameter *sio-done-at* #xFFFFFFFFFFFFFFFF)
(defparameter *sio-ack-at* #xFFFFFFFFFFFFFFFF)

(defun sio-reset ()
  (setq *sio-ctrl* 0 *sio-mode* 0 *sio-baud* #x88 *sio-stat* 0 *sio-rx* #xFF *sio-rx-full* 0
        *sio-step* 0 *sio-dev* 0 *sio-done-at* ev-never *sio-ack-at* ev-never)
  nil)

(defun sio-schedule ()
  (sched-at ev-sio (min *sio-done-at* *sio-ack-at*)))

(defun pad-switches-wire ()
  "pad 1's switch halfword as sent: active low"
  (let ((s (host-pad-state 0)))
    (logand (lognot s) #xFFFF)))

(defun sio-answer (b)
  "the device's answer to byte B -> the byte; *SIO-ACK* says whether it acknowledges"
  (declare (type u32 b))
  (let ((step *sio-step*) (port (if (logbitp 13 *sio-ctrl*) 1 0)))
    (setq *sio-step* (+ step 1) *sio-ack* 0)
    (if (= step 0)
        (cond ((and (= b 1) (= port 0) (logbitp 32 (host-pad-state 0)))
               (setq *sio-dev* 1 *sio-ack* 1)
               #xFF)
              ((and (= b #x81) (= (aref *card-on* port) 1))
               (setq *sio-dev* 3 *sio-ack* 1)
               #xFF)
              (t (setq *sio-dev* 2) #xFF))
        (case *sio-dev*
          (1 (case step
               (1 (setq *sio-ack* 1) #x41)
               (2 (setq *sio-ack* 1) #x5A)
               (3 (setq *sio-ack* 1) (logand (pad-switches-wire) #xFF))
               (4 (ash (pad-switches-wire) -8))
               (t #xFF)))
          (3 (let ((r (card-answer port step b)))
               (setq *sio-ack* (if (>= r 256) 1 0))
               (logand r #xFF)))
          (t #xFF)))))

(defun sio-event ()
  (when (<= *sio-done-at* *now*)
    (setq *sio-done-at* ev-never
          *sio-rx* (sio-answer *sio-tx*) *sio-rx-full* 1)
    (when (= *sio-ack* 1)
      (setq *sio-ack-at* (+ *now* 100))))
  (when (<= *sio-ack-at* *now*)
    (setq *sio-ack-at* ev-never)
    (when (logbitp 12 *sio-ctrl*)
      (setq *sio-stat* (logior *sio-stat* #x200))
      (irq-raise +irq-sio+)))
  (sio-schedule))

(defun sio-read (o)
  "the port at offset O (40h-4Fh) as 32 bits"
  (declare (type u32 o))
  (case (logand o #xC)
    (0 (let ((v *sio-rx*))
         (setq *sio-rx-full* 0)
         (logior v (* #x01010100 #xFF))))
    (4 (logior (logand *sio-stat* #x208)
               (if (= *sio-done-at* ev-never) 5 1)
               (ash *sio-rx-full* 1)
               (if (< *sio-ack-at* ev-never) #x80 0)))
    (8 (logior *sio-mode* (ash *sio-ctrl* 16)))
    (t (ash *sio-baud* 16))))

(defun sio-write (o v)
  (declare (type u32 o v))
  (case (logand o #xE)
    (0 (setq *sio-tx* (logand v #xFF) *sio-done-at* (+ *now* (* 8 (max 1 *sio-baud*))))
       (sio-schedule))
    (8 (setq *sio-mode* (logand v #x1FF)))
    (#xA (let ((old *sio-ctrl*))
           (setq *sio-ctrl* (logand v #x3F2F))
           (when (logbitp 4 v) (setq *sio-stat* (logand *sio-stat* (lognot #x208))))
           (when (logbitp 6 v) (sio-reset))
           ;; deselected (DTR off) or another port: the next byte starts a new sequence
           (when (or (not (logbitp 1 *sio-ctrl*)) (/= (logand old #x2000) (logand *sio-ctrl* #x2000)))
             (setq *sio-step* 0 *sio-dev* 0))))
    (#xE (setq *sio-baud* (logand v #xFFFF)))
    (t nil))
  nil)
