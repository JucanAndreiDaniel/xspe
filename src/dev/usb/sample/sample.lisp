;;;; sample.lisp - sample USB host: a run bit and a doorbell that takes one transfer descriptor.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows an :act bit beside a stored one. A real controller derives from dev.usb.core.

(in-package :dev.usb.sample)

(defstruct (sample-usb (:include dev))
  (cmd 0 :type u32)
  (status 0 :type u32)
  (portsc 0 :type u32)
  (td-pa 0 :type u32)
  (xfers 0 :type u64))

(defun doorbell (u)
  (declare (type sample-usb u))
  (when (logbitp 0 (sample-usb-cmd u))
    (let ((td-hdr (dev-dma-read32 (sample-usb-td-pa u))))
      (declare (ignore td-hdr))
      (set-devfield sample-usb status done 1)
      (setf (sample-usb-xfers u) (+ (sample-usb-xfers u) 1)
            (dev-irq u) 1)))
  nil)

(defdevice sample-usb :size #x1000 :lanes t :state (sample-usb u :declared t)
  :rest (dev-read u off)
  :rest-write ((dev-store u off v mask)))

(defdevreg sample-usb cmd    #x00 :fields ((run 0) (ring 1 1 :act ((doorbell u)))))
(defdevreg sample-usb status #x04 :fields ((done 0 1 :w1c))
  :write ((when (= (sample-usb-status u) 0) (setf (dev-irq u) 0))))
(defdevreg sample-usb portsc #x08 :fields ((connected 0) (enabled 1)))
(defdevreg sample-usb td-pa  #x0C)

(define-device-access sample-usb)

(defun sample-usb-reset (u)
  (declare (type sample-usb u))
  (dev-reset u)
  (sample-usb-registers-reset u)
  (setf (sample-usb-xfers u) 0)
  nil)
