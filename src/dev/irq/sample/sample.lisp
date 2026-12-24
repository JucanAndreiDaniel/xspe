;;;; sample.lisp - sample interrupt controller: pending, enable, claim and end of interrupt.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows a :ro register, a read that acts (:read-acts), and a :wo command register, which acts where the write has its
;;;; low byte (MASK).

(in-package :dev.irq.sample)

(defstruct (sample-irq (:include dev))
  (pending 0 :type u32)
  (enable 0 :type u32)
  (active 0 :type u32))

(defun unserved (ic)
  "the lines that are pending, enabled and not claimed"
  (declare (type sample-irq ic))
  (logand (sample-irq-pending ic) (sample-irq-enable ic) (wrap 32 (lognot (sample-irq-active ic)))))

(defun update-irq-line (ic)
  (declare (type sample-irq ic))
  (setf (dev-irq ic) (if (/= (unserved ic) 0) 1 0))
  nil)

(defun claim (ic)
  "the lowest unserved line plus 1, which is then claimed; 0 for none"
  (declare (type sample-irq ic))
  (let ((vis (unserved ic)))
    (declare (type u32 vis))
    (if (= vis 0)
        0
        (let ((idx (ctz 32 vis)))
          (setf (sample-irq-active ic) (logior (sample-irq-active ic) (ash 1 idx)))
          (update-irq-line ic)
          (+ idx 1)))))

(defun complete (ic line)
  (declare (type sample-irq ic) (type u32 line))
  (setf (sample-irq-active ic) (logand (sample-irq-active ic) (wrap 32 (lognot (ash 1 line)))))
  (update-irq-line ic))

(defdevice sample-irq :size #x1000 :lanes t :state (sample-irq ic :declared t)
  :rest (dev-read ic off)
  :rest-write ((dev-store ic off v mask)))

(defdevreg sample-irq pending #x00 :access :ro)
(defdevreg sample-irq enable  #x04 :write ((update-irq-line ic)))
(defdevreg sample-irq claim   #x08 :access :ro :read (claim ic) :read-acts t)
(defdevreg sample-irq eoi     #x0C :access :wo :keep 0 :write ((when (logtest mask #xFF) (complete ic (logand written 31)))))

(define-device-access sample-irq)

(defun sample-irq-reset (ic)
  (declare (type sample-irq ic))
  (dev-reset ic)
  (sample-irq-registers-reset ic)
  (setf (sample-irq-active ic) 0)
  nil)

(defun sample-irq-raise (ic line)
  (declare (type sample-irq ic) (type u32 line))
  (when (< line 32)
    (setf (sample-irq-pending ic) (logior (sample-irq-pending ic) (ash 1 line)))
    (update-irq-line ic))
  nil)

(defun sample-irq-lower (ic line)
  (declare (type sample-irq ic) (type u32 line))
  (when (< line 32)
    (setf (sample-irq-pending ic) (logand (sample-irq-pending ic) (wrap 32 (lognot (ash 1 line)))))
    (update-irq-line ic))
  nil)

(defun sample-irq-pending-p (ic)
  (declare (type sample-irq ic))
  (/= (dev-irq ic) 0))
