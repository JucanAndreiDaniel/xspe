;;;; sample.lisp - sample timer: a countdown in guest cycles, one-shot or periodic.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows named control bits, devfield and set-devfield, a register that moves with time alone (:moves), and time that
;;;; comes from the machine, never the host.

(in-package :dev.timer.sample)

(defstruct (sample-timer (:include dev))
  (ctrl 0 :type u32)
  (reload 0 :type u32)
  (count 0 :type u32)
  (status 0 :type u32)
  (ticks 0 :type u64))

(defdevice sample-timer :size #x1000 :lanes t :state (sample-timer tm :declared t)
  :rest (dev-read tm off)
  :rest-write ((dev-store tm off v mask)))

(defdevreg sample-timer ctrl   #x00 :fields ((enable 0) (periodic 1) (irq-enable 2)))
(defdevreg sample-timer reload #x04)
(defdevreg sample-timer count  #x08 :moves t)
(defdevreg sample-timer status #x0C :fields ((expired 0 1 :w1c))
  :write ((when (= (sample-timer-status tm) 0) (setf (dev-irq tm) 0))))

(define-device-access sample-timer)

(defun sample-timer-reset (tm)
  (declare (type sample-timer tm))
  (dev-reset tm)
  (sample-timer-registers-reset tm)
  (setf (sample-timer-ticks tm) 0)
  nil)

(defun sample-timer-tick (tm cycles)
  "Advance by CYCLES of the machine's virtual clock."
  (declare (type sample-timer tm) (type u32 cycles))
  (setf (sample-timer-ticks tm) (+ (sample-timer-ticks tm) cycles))
  (when (= (devfield sample-timer ctrl enable) 1)
    (let ((cnt (sample-timer-count tm)))
      (declare (type u32 cnt))
      (if (> cnt cycles)
          (setf (sample-timer-count tm) (- cnt cycles))
          (progn
            (set-devfield sample-timer status expired 1)
            (when (= (devfield sample-timer ctrl irq-enable) 1)
              (setf (dev-irq tm) 1))
            (if (= (devfield sample-timer ctrl periodic) 1)
                (setf (sample-timer-count tm) (sample-timer-reload tm))
                (progn
                  (setf (sample-timer-count tm) 0)
                  (set-devfield sample-timer ctrl enable 0)))))))
  nil)
