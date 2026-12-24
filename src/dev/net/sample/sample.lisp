;;;; sample.lisp - sample network card: a link switch and a transmit length that sends.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows sockets through lib:net alone, and writes that act after the value is stored.

(in-package :dev.net.sample)

(defstruct (sample-net (:include dev))
  (ctrl 0 :type u32)
  (status 0 :type u32)
  (tx-pa 0 :type u32)
  (tx-len 0 :type u32)
  (sock +net-fail+ :type u32)
  (tx-frames 0 :type u64))

(defun link (n)
  "the socket is opened when the link first comes up"
  (declare (type sample-net n))
  (when (and (logbitp 0 (sample-net-ctrl n)) (= (sample-net-sock n) +net-fail+))
    (setf (sample-net-sock n) (net-open +net-inet+ +net-dgram+ 0)))
  (set-devfield sample-net status up (logand (sample-net-ctrl n) 1))
  nil)

(defun transmit (n)
  (declare (type sample-net n))
  (when (> (sample-net-tx-len n) 0)
    (let ((first-byte (dev-dma-read8 (sample-net-tx-pa n))))
      (declare (ignore first-byte))
      (setf (sample-net-tx-frames n) (+ (sample-net-tx-frames n) 1))
      (set-devfield sample-net status sent 1)
      (setf (dev-irq n) 1)))
  nil)

(defdevice sample-net :size #x1000 :lanes t :state (sample-net n :declared t)
  :rest (dev-read n off)
  :rest-write ((dev-store n off v mask)))

(defdevreg sample-net ctrl   #x00 :write ((link n)))
(defdevreg sample-net status #x04 :fields ((up 0 1 :ro) (sent 1 1 :w1c))
  :write ((when (= (devfield sample-net status sent) 0) (setf (dev-irq n) 0))))
(defdevreg sample-net tx-pa  #x08)
(defdevreg sample-net tx-len #x0C :write ((transmit n)))

(define-device-access sample-net)

(defun sample-net-reset (n)
  (declare (type sample-net n))
  (dev-reset n)
  (sample-net-registers-reset n)
  (when (/= (sample-net-sock n) +net-fail+)
    (net-close (sample-net-sock n))
    (setf (sample-net-sock n) +net-fail+))
  (setf (sample-net-tx-frames n) 0)
  nil)
