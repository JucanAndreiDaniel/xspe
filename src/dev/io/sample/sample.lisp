;;;; sample.lisp - sample GPIO port: direction, output, pins and per-pin interrupts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows a :ro register computed at each read and a 32-bit :w1c register.

(in-package :dev.io.sample)

(defstruct (sample-io (:include dev))
  (dir 0 :type u32)
  (out 0 :type u32)
  (irq-en 0 :type u32)
  (irq-sts 0 :type u32)
  (ext-in 0 :type u32))

(defun refresh-irq (d)
  (declare (type sample-io d))
  (setf (dev-irq d) (if (/= (logand (sample-io-irq-sts d) (sample-io-irq-en d)) 0) 1 0))
  nil)

(defdevice sample-io :size #x1000 :lanes t :state (sample-io d :declared t)
  :rest (dev-read d off)
  :rest-write ((dev-store d off v mask)))

(defdevreg sample-io dir     #x00)                                        ; 1: the pin is an output
(defdevreg sample-io out     #x04)
(defdevreg sample-io in      #x08 :access :ro
  :read (logior (logand (sample-io-out d) (sample-io-dir d))
                (logand (sample-io-ext-in d) (wrap 32 (lognot (sample-io-dir d))))))
(defdevreg sample-io irq-en  #x0C :write ((refresh-irq d)))
(defdevreg sample-io irq-sts #x10 :fields ((pins 0 32 :w1c)) :write ((refresh-irq d)))

(define-device-access sample-io)

(defun sample-io-reset (d)
  (declare (type sample-io d))
  (dev-reset d)
  (sample-io-registers-reset d)
  (setf (sample-io-ext-in d) 0)
  nil)

(defun sample-io-set-pins (d pins)
  "Drive the input pins and latch their rising edges."
  (declare (type sample-io d) (type u32 pins))
  (let ((rising (logand pins (wrap 32 (lognot (logior (sample-io-ext-in d) (sample-io-dir d)))))))
    (declare (type u32 rising))
    (setf (sample-io-ext-in d) pins)
    (when (/= rising 0)
      (setf (sample-io-irq-sts d) (logior (sample-io-irq-sts d) rising))
      (refresh-irq d)))
  nil)
