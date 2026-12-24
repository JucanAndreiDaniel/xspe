;;;; io.lisp - the Mega Drive's I/O chip: version register, ports 1 and 2, 3-button and 6-button TH protocol.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [GENSOFT] "I/O", [PLUTIEDEV] "Reading the controllers", "6-button
;;;; controller". The I/O area is A10000h-A1001Fh, a byte register at each
;;;; odd address (mem.lisp):
;;;;
;;;;   A10001h  the version: bit 7 export, bit 6 PAL, bit 5 no expansion
;;;;            unit, bits 3-0 hardware version (0: no TMSS)
;;;;   A10003h, A10005h, A10007h   data of ports 1, 2 and expansion
;;;;   A10009h, A1000Bh, A1000Dh   control of ports 1, 2 and expansion
;;;;   A1000Fh-A1001Fh             serial registers (kept; transfers not described)
;;;;
;;;; 6-button pad TH protocol on ports 1 and 2 (backward compatible with
;;;; 3-button reads): each TH transition advances an 8-phase counter (reset
;;;; after ~1.5 ms idle = 80000 master clocks):
;;;;   phase 0, 2, 4 (TH=1):  1  C      B    Right Left Down Up
;;;;   phase 1, 3    (TH=0):  0  Start  A    0     0    Down Up
;;;;   phase 5       (TH=0):  0  Start  A    0     0    0    0   (6-button ID)
;;;;   phase 6       (TH=1):  1  C      B    Mode  X    Y    Z
;;;;   phase 7       (TH=0):  0  Start  A    1     1    1    1
;;;;
;;;; Host pad mapping: d-pad -> U/D/L/R, Square -> A, Cross -> B, Circle -> C,
;;;; Start -> Start, L1 -> X, Triangle -> Y, R1 -> Z, Select -> Mode.

(in-package :sys.md)

(defconstant +pad-timeout+ 80000)       ; ~1.5 ms in master clocks

(declaim (type (simple-array (unsigned-byte 8) (3)) *port-data* *port-ctrl*)
         (type (simple-array (unsigned-byte 8) (16)) *serial*)
         (type (simple-array (unsigned-byte 16) (2)) *pad*)
         (type (simple-array (unsigned-byte 8) (2)) *pad-cnt* *pad-th-prev*)
         (type (simple-array (unsigned-byte 64) (2)) *pad-th-time*))

(defparameter *port-data* (make-array 3 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *port-ctrl* (make-array 3 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *serial* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
;; pressed bits: 0..7 Up Down Left Right B C A Start, 8..11 Z Y X Mode
(defparameter *pad* (make-array 2 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *pad-cnt* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *pad-th-prev* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 1))
(defparameter *pad-th-time* (make-array 2 :element-type '(unsigned-byte 64) :initial-element 0))

(defun version-reg ()
  (logior (ash *overseas* 7) (ash *pal* 6) #x20))

(defun pad-update-th (p th)
  "track TH edges on port P (0 or 1) for the 6-button counter"
  (declare (type u8 p th))
  (when (> (- *now* (aref *pad-th-time* p)) +pad-timeout+)
    (setf (aref *pad-cnt* p) 0))
  (when (/= th (aref *pad-th-prev* p))
    (setf (aref *pad-th-prev* p) th
          (aref *pad-th-time* p) *now*)
    (let ((c (aref *pad-cnt* p)))
      (declare (type u8 c))
      (if (= th 0)
          ;; falling edge -> odd phase (1, 3, 5, 7)
          (setf (aref *pad-cnt* p) (logand (+ (logior c 1) (if (logbitp 0 c) 2 0)) 7))
          ;; rising edge -> even phase (2, 4, 6, 0)
          (setf (aref *pad-cnt* p) (logand (+ c 1) 7)))))
  nil)

(defun pad-lines (p th)
  "the 6-button pad's pins 5-0 (and TH) on port P for TH 1 or 0"
  (declare (type u8 p th))
  (when (> (- *now* (aref *pad-th-time* p)) +pad-timeout+)
    (setf (aref *pad-cnt* p) 0))
  (let ((n (logxor (aref *pad* p) #xFFF))
        (phase (aref *pad-cnt* p)))
    (declare (type u16 n) (type u8 phase))
    (if (= th 1)
        (if (= phase 6)
            ;; Phase 6: TH=1, C(5), B(4), Mode(3), X(2), Y(1), Z(0)
            (logior #x40 (logand n #x30) (logand (ash n -8) #x0F))
            ;; Phases 0, 2, 4: TH=1, C(5), B(4), R(3), L(2), D(1), U(0)
            (logior #x40 (logand n #x3F)))
        (let ((sa (logior (ash (logand (ash n -6) 1) 4) (ash (logand (ash n -7) 1) 5))))
          (declare (type u8 sa))
          (cond ((= phase 5) sa)                               ; Phase 5: 0 Start A 0 0 0 0
                ((= phase 7) (logior sa #x0F))                 ; Phase 7: 0 Start A 1 1 1 1
                (t (logior sa (logand n 3))))))))              ; Phases 1, 3: 0 Start A 0 0 D U

(defun port-read (p)
  "port P's data register as read: outputs as written, inputs from controller"
  (declare (type u8 p))
  (let* ((ctrl (aref *port-ctrl* p)) (data (aref *port-data* p))
         (th (if (logbitp 6 ctrl) (logand (ash data -6) 1) 1))
         (lines (if (< p 2) (pad-lines p th) #x7F)))
    (declare (type u8 ctrl data th lines))
    (logior (logand data (logior ctrl #x80)) (logand lines (logand (lognot ctrl) #x7F)))))

;; a byte register at each odd address; the even one below it gives the same (IO-READ8)
(defdevice md-io :size #x20 :width 8)
(defdevreg md-io version 1 :access :ro :read (version-reg))
(defdevreg md-io data    (3  :count 3 :stride 2) :place (aref *port-data* i) :read (port-read i)
  :write ((when (and (< i 2) (logbitp 6 (aref *port-ctrl* i)))
            (pad-update-th i (logand (ash v -6) 1)))))
(defdevreg md-io control (9  :count 3 :stride 2) :place (aref *port-ctrl* i)
  :write ((when (< i 2)
            (pad-update-th i (if (logbitp 6 v) (logand (ash (aref *port-data* i) -6) 1) 1)))))
(defdevreg md-io serial  (15 :count 9 :stride 2) :place (aref *serial* (+ i 7)))
(define-device-access md-io)

(defun io-read8 (a)
  "the I/O register at A10000h + (A & 1Fh)"
  (declare (type u32 a))
  (md-io-read (logior (logand a #x1F) 1)))

(defun io-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (md-io-write (logior (logand a #x1F) 1) v))

;; the Mega Drive's 6-button pad (Up Down Left Right B C A Start Z Y X Mode) solved onto *HID-CONTROLS*
(defhid-pad md-pad
  (up    :button :place (-30 -10) :bit 0)
  (down  :button :place (-30 10)  :bit 1)
  (left  :button :place (-40 0)   :bit 2)
  (right :button :place (-20 0)   :bit 3)
  (b     :button :place (30 10)   :bit 4)
  (c     :button :place (40 0)    :bit 5)
  (a     :button :place (20 0)    :bit 6)
  (start :button :place (10 -5)   :bit 7 :role :start)
  (z     :button :place (30 -30)  :bit 8)
  (y     :button :place (30 -10)  :bit 9)
  (x     :button :place (-30 -30) :bit 10)
  (mode  :button :place (-10 -5)  :bit 11 :role :select))

(defun pad-set (p s)
  "slot P's sample S (abstract button bits) onto port P's 6-button pad"
  (declare (type u8 p) (type u64 s))
  (when (< p 2)
    (setf (aref *pad* p) (hid-pad-buttons md-pad s p)))
  nil)

(defun io-power-on ()
  (dotimes (p 3) (setf (aref *port-data* p) 0 (aref *port-ctrl* p) 0))
  (dotimes (r 16) (setf (aref *serial* r) 0))
  (setf (aref *serial* 7) #xFF (aref *serial* 10) #xFF (aref *serial* 13) #xFF)
  (dotimes (p 2)
    (setf (aref *pad* p) 0 (aref *pad-cnt* p) 0 (aref *pad-th-prev* p) 1 (aref *pad-th-time* p) 0))
  nil)
