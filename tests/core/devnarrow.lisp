;;;; devnarrow.lisp - devices of 8 and 16 bits (src/core/devreg.lisp): registers kept elsewhere, two at one offset, bits that
;;;; read 1, a raw range and rest, accesses of a part of a word; evaluated and lowered.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(declaim (type u32 *dn-rest*) (type u16 *dn-count* *dn-reload*) (type u8 *dn-lost* *dn-at* *dn-rang*))
(defparameter *dn-rest* 0)
(defparameter *dn-count* #x1234)
(defparameter *dn-reload* 0)
(defparameter *dn-lost* 0)
(defparameter *dn-at* 0)
(defparameter *dn-rang* 0)

;; a serial port of 8 bits, whose first two offsets are the divisor while a bit of the line control is set
(defdevice dn-port :size #x80 :width 8 :rest (logxor off #xFF) :rest-write ((setq *dn-lost* v *dn-at* off)))
(defdevreg dn-port divisor-low  0 :when (logbitp 7 (devreg dn-port line)))
(defdevreg dn-port divisor-high 1 :when (logbitp 7 (devreg dn-port line)))
(defdevreg dn-port received     0 :access :ro :var *dn-in* :reset #x5A)
(defdevreg dn-port sent         0 :access :wo :slot t :write ((setq *dn-rang* (wrap 8 (+ *dn-rang* 1)))))
(defdevreg dn-port enable       1 :keep #x0F)
(defdevreg dn-port line         3)
(defdevreg dn-port pins         4 :fields ((up 0 2 :w1s) (over 2 2 :w1t) (held 4 2 :w0c) (gone 6 1 :w1c)) :reset #x7C)
(defdevreg dn-port status       5 :ones #x60 :fields ((ready 0 1 :is 1) (error 1 2 :ro)) :reset 2)
(defdevreg dn-port count-low    8 :access :ro :place (ldb (byte 8 0) *dn-count*))
(defdevreg dn-port reload-low   8 :access :wo :place (ldb (byte 8 0) *dn-reload*) :write ((setq *dn-count* *dn-reload*)))
(defdevreg dn-port count-high   9 :access :ro :place (ldb (byte 8 8) *dn-count*))
(defdevreg dn-port reload-high  9 :access :wo :place (ldb (byte 8 8) *dn-reload*) :write ((setq *dn-count* *dn-reload*)))
(defdevreg dn-port level       (#x10 :count 4 :stride 2) :reset 7)
(defdevreg dn-port wave        (#x20 :count 64))
(define-device-access dn-port :read dn-in8 :write dn-out8 :reset dn-off)

;; 16 bits, the slots of a structure that has others too, written in parts, the high byte first
(defstruct (dn-chip (:conc-name dn-chip-)) (mode 0 :type u16) (other 9 :type u32) (data (make-array 4 :element-type '(unsigned-byte 16) :initial-element 0) :type (simple-array u16 (4))))
(defdevice dn-wide :size #x10 :width 16 :lanes t :order :be :state (dn-chip c :declared t)
  :rest-write ((setq *dn-rest* (logior (ash mask 16) v))))     ; an offset with no register: its bits and the word
(defdevreg dn-wide mode 0 :fields ((speed 0 4) (busy 4 1 :ro) (done 15 1 :w1c)) :reset #x8010)
(defdevreg dn-wide data (8 :count 4))
(define-device-access dn-wide :parts (dn-wide-get dn-wide-put))

;; 32 bits, the low byte first
(defdevice dn-low :size 8 :lanes t :order :le)
(defdevreg dn-low a 0)
(defdevreg dn-low b 4 :keep #xFFFF)
(define-device-access dn-low :parts (dn-low-get dn-low-put))
(define-quiet-reads dn-quiet (dn-wide #x100 #x20))

(defparameter *dn-chip* (make-dn-chip))
(declaim (type dn-chip *dn-chip*))

(defun dn-line (tag x)
  (declare (type u32 tag x))
  (host-write-udec tag)
  (host-write-string " ") (host-write-hex x 8)
  (host-newline))

(define-entry main "main" ()
  (dn-off)
  (dn-line 1 (logior (ash (dn-in8 0) 8) (dn-in8 1)))
  (dn-out8 0 #x11) (dn-out8 1 #xFF)
  (dn-line 2 (logior (ash *dn-rang* 24) (ash (devreg dn-port sent) 16) (ash (dn-in8 0) 8) (dn-in8 1)))
  (dn-out8 3 #x80) (dn-out8 0 #x22) (dn-out8 1 #x33)
  (dn-line 3 (logior (ash *dn-rang* 24) (ash (devreg dn-port sent) 16) (ash (dn-in8 0) 8) (dn-in8 1)))
  (dn-out8 3 0)
  (dn-line 4 (logior (ash (dn-in8 0) 8) (dn-in8 1)))
  (dn-line 5 (dn-in8 4))
  (dn-out8 4 #x55)                      ; up |= 1; over ^= 1; held &= 1; gone cleared by its 1
  (dn-line 6 (dn-in8 4))
  (dn-out8 5 #xFF)
  (dn-line 7 (dn-in8 5))
  (dn-line 8 (logior (ash (dn-in8 9) 8) (dn-in8 8)))
  (dn-out8 8 #xCD) (dn-out8 9 #xAB)
  (dn-line 9 (logior (ash (dn-in8 9) 8) (dn-in8 8)))
  (dn-out8 #x14 #x42) (dn-out8 #x15 #x43)
  (dn-line 10 (logior (ash (dn-in8 #x14) 24) (ash (dn-in8 #x15) 16) (ash *dn-lost* 8) *dn-at*))
  (dn-out8 #x20 1) (dn-out8 #x5F 2) (dn-out8 #x60 3)
  (dn-line 11 (logior (ash (dn-in8 #x20) 24) (ash (dn-in8 #x5F) 16) (ash (dn-in8 #x60) 8) (devreg dn-port wave 63)))
  (dn-line 12 (dn-in8 #x85))            ; past the window: offset 5
  (dn-off)
  (dn-line 13 (logior (ash (dn-in8 #x14) 24) (ash (dn-in8 #x5F) 16) (ash (dn-in8 4) 8) (dn-in8 8)))
  (let ((c *dn-chip*))
    (dn-wide-registers-reset c)
    (dn-line 14 (logior (ash (dn-wide-get c 0 1) 24) (ash (dn-wide-get c 1 1) 16) (dn-wide-get c 0 2)))
    (dn-wide-put c 1 1 #xFF)            ; the low byte alone: DONE stays
    (dn-line 15 (dn-wide-read c 0))
    (dn-wide-put c 0 1 #x80)
    (dn-line 16 (dn-wide-read c 0))
    (dn-wide-put c #xA 1 #xAA) (dn-wide-put c #xB 1 #xBB) (dn-wide-put c #xE 2 #x1234)
    (dn-line 17 (logior (ash (dn-wide-read c #xA) 16) (dn-wide-read c #xE)))
    (dn-line 18 (dn-chip-other c))
    (dn-wide-put c 3 1 #xEE)            ; no register at 2: the low byte's bits
    (dn-line 23 *dn-rest*))
  (dn-low-put 0 4 #x44332211) (dn-low-put 1 1 #xEE) (dn-low-put 6 2 #x9999) (dn-low-put 4 2 #x7788)
  (dn-line 19 (dn-low-read 0))
  (dn-line 20 (logior (ash (dn-low-get 1 1) 24) (dn-low-get 2 2)))
  (dn-line 21 (dn-low-read 4))
  (dn-line 22 (logior (dn-quiet #x100) (ash (dn-quiet #x120) 1)))
  0)
