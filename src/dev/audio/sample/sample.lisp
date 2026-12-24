;;;; sample.lisp - sample audio device: a few registers over a bank of voices.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows :fields with a :w1c bit, a :wo data register that is kept (so that its two bytes may come one after the other),
;;;; :keep, a reset value, and :rest for the offsets with no register.

(in-package :dev.audio.sample)

(defconstant +rf-unsupported+ 0)

(defaudbank sample-voices 4 saud-)

(defstruct (sample-audio (:include dev))
  (voices (make-sample-voices) :type sample-voices)
  (ctrl 0 :type u32)
  (status 0 :type u32)
  (gain 32767 :type u32)
  (sample 0 :type u32)
  (last-out 0 :type s32))

(defdevice sample-audio :size #x1000 :lanes t :state (sample-audio a :declared t)
  :rest (dev-read a off)
  :rest-write ((when (>= off #x100)
                 (dev-refuse a +rf-unsupported+ "sample-audio: unimplemented register " (hex off 8)))
               (dev-store a off v mask)))

(defdevreg sample-audio ctrl   #x00 :fields ((enable 0) (irq-enable 1)))
(defdevreg sample-audio status #x04 :fields ((done 0 1 :w1c))
  :write ((when (= (sample-audio-status a) 0) (setf (dev-irq a) 0))))
(defdevreg sample-audio gain   #x08 :keep #x7FFF :reset 32767)          ; Q15
(defdevreg sample-audio sample #x0C :access :wo :keep #xFFFF             ; signed 16 bits
  :write ((setf (aref (saud-out (sample-audio-voices a)) 0) (sext 16 (sample-audio-sample a)))))

(define-device-access sample-audio)

(defun sample-audio-reset (a)
  (declare (type sample-audio a))
  (dev-reset a)
  (sample-audio-registers-reset a)
  (setf (sample-audio-last-out a) 0)
  (dotimes (v 4)
    (setf (aref (saud-phase (sample-audio-voices a)) v) 0
          (aref (saud-out (sample-audio-voices a)) v) 0))
  nil)

(defun sample-audio-step (a)
  "Mix the voices into 16 bits and raise the period interrupt."
  (declare (type sample-audio a))
  (when (= (devfield sample-audio ctrl enable) 0)
    (setf (sample-audio-last-out a) 0)
    (return-from sample-audio-step 0))
  (let ((acc 0))
    (declare (type s32 acc))
    (dotimes (v 4)
      (setq acc (+ acc (aref (saud-out (sample-audio-voices a)) v))))
    (let ((out (aud-sat16 (aud-q15 acc (sample-audio-gain a)))))
      (setf (sample-audio-last-out a) out)
      (set-devfield sample-audio status done 1)
      (when (= (devfield sample-audio ctrl irq-enable) 1)
        (setf (dev-irq a) 1))
      out)))
