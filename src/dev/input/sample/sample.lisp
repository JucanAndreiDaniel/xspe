;;;; sample.lisp - sample pad controller: the abstract HID state latched into registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows :ro latches that the device fills, a :ro bit and a :w1c bit in one register, and set-devfield.

(in-package :dev.input.sample)

(defstruct (sample-input (:include dev))
  (ctrl 0 :type u32)
  (status 0 :type u32)
  (buttons 0 :type u32)
  (axis-lx 0 :type u32)
  (slot 0 :type u32)
  (last-buttons 0 :type u32))

(defdevice sample-input :size #x1000 :lanes t :state (sample-input d :declared t)
  :rest (dev-read d off)
  :rest-write ((dev-store d off v mask)))

(defdevreg sample-input ctrl    #x00 :fields ((irq-on-change 0)))
(defdevreg sample-input status  #x04 :fields ((connected 0 1 :ro) (changed 1 1 :w1c))
  :write ((when (= (devfield sample-input status changed) 0) (setf (dev-irq d) 0))))
(defdevreg sample-input buttons #x08 :access :ro)
(defdevreg sample-input axis-lx #x0C :access :ro)                        ; signed 16 bits

(define-device-access sample-input)

(defun sample-input-reset (d)
  (declare (type sample-input d))
  (dev-reset d)
  (sample-input-registers-reset d)
  (setf (sample-input-last-buttons d) 0)
  nil)

(defun sample-input-poll (d)
  "Latch the HID slot into the registers."
  (declare (type sample-input d))
  (let* ((raw (host-hid-sample (sample-input-slot d)))
         (buttons (wrap 32 raw)))
    (declare (type u64 raw) (type u32 buttons))
    (setf (sample-input-buttons d) buttons
          (sample-input-axis-lx d) (wrap 16 (host-hid-axis (sample-input-slot d) hid-lx)))
    (set-devfield sample-input status connected (logand (ash raw -32) 1))
    (when (and (/= buttons (sample-input-last-buttons d)) (= (devfield sample-input ctrl irq-on-change) 1))
      (set-devfield sample-input status changed 1)
      (setf (dev-irq d) 1))
    (setf (sample-input-last-buttons d) buttons))
  nil)
