;;;; sample.lisp - sample memory controller: one aperture and the address it last refused.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows :fields with a :w1c bit that takes the interrupt back, a :ro register that only the device writes, and a
;;;; translation that reads registers.

(in-package :dev.mem.sample)

(defconstant +rf-out-of-range+ 0)

(defstruct (sample-mem (:include dev))
  (base 0 :type u32)
  (limit 0 :type u32)
  (ctrl 0 :type u32)
  (fault-addr 0 :type u32)
  (phys-bias 0 :type u64))

(defdevice sample-mem :size #x1000 :lanes t :state (sample-mem m :declared t)
  :rest (dev-read m off)
  :rest-write ((dev-store m off v mask)))

(defdevreg sample-mem base       #x00)
(defdevreg sample-mem limit      #x04)                                    ; bytes
(defdevreg sample-mem ctrl       #x08 :fields ((enable 0) (fault 1 1 :w1c))
  :write ((when (= (devfield sample-mem ctrl fault) 0) (setf (dev-irq m) 0))))
(defdevreg sample-mem fault-addr #x0C :access :ro)

(define-device-access sample-mem)

(defun sample-mem-reset (m)
  (declare (type sample-mem m))
  (dev-reset m)
  (sample-mem-registers-reset m)
  (setf (sample-mem-phys-bias m) 0)
  nil)

(defun sample-mem-translate (m ea)
  "Where EA lies behind the aperture; outside it: the fault bit, the interrupt and 0."
  (declare (type sample-mem m) (type u64 ea))
  (let ((base (sample-mem-base m))
        (limit (sample-mem-limit m)))
    (declare (type u64 base limit))
    (if (and (= (devfield sample-mem ctrl enable) 1)
             (>= ea base)
             (< (- ea base) limit))
        (+ (sample-mem-phys-bias m) (- ea base))
        (progn
          (setf (sample-mem-fault-addr m) (wrap 32 ea))
          (dev-refuse m +rf-out-of-range+ "sample-mem: address " (hex ea 8) " outside aperture")
          (set-devfield sample-mem ctrl fault 1)
          (setf (dev-irq m) 1)
          0))))
