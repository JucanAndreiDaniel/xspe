;;;; sample.lisp - sample display controller: the scanout surface flipped into the graphics state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows core's GFX-FLIP as the one way out; a surface of RGBA pixels goes through dev.video.fb.

(in-package :dev.video.sample)

;; the draw state, and one as it is at power-on, from which a reset fills it: a state is made once, never in a call
(defparameter *video-gfx* (make-gfx))
(defparameter *video-gfx-fresh* (make-gfx))

(defstruct (sample-video (:include dev))
  (ctrl 0 :type u32)
  (status 0 :type u32)
  (fb-addr 0 :type u32)
  (width 0 :type u32)
  (height 0 :type u32)
  (pitch 0 :type u32)
  (frames 0 :type u64))

(defdevice sample-video :size #x1000 :lanes t :state (sample-video s :declared t)
  :rest (dev-read s off)
  :rest-write ((dev-store s off v mask)))

(defdevreg sample-video ctrl    #x00 :fields ((enable 0) (vblank-irq 1)))
(defdevreg sample-video status  #x04 :fields ((vblank 0 1 :w1c))
  :write ((when (= (sample-video-status s) 0) (setf (dev-irq s) 0))))
(defdevreg sample-video fb-addr #x08)
(defdevreg sample-video width   #x0C)
(defdevreg sample-video height  #x10)
(defdevreg sample-video pitch   #x14)

(define-device-access sample-video)

(defun sample-video-reset (s)
  (declare (type sample-video s))
  (dev-reset s)
  (sample-video-registers-reset s)
  (gfx-copy-state *video-gfx* *video-gfx-fresh*)
  (setf (sample-video-frames s) 0)
  nil)

(defun sample-video-scanout (s)
  "Flip the configured surface and latch vblank."
  (declare (type sample-video s))
  (when (= (devfield sample-video ctrl enable) 1)
    (gfx-flip *video-gfx* 0 (sample-video-fb-addr s) (sample-video-width s) (sample-video-height s)
              (sample-video-pitch s) 0)
    (setf (sample-video-frames s) (+ (sample-video-frames s) 1))
    (set-devfield sample-video status vblank 1)
    (when (= (devfield sample-video ctrl vblank-irq) 1)
      (setf (dev-irq s) 1)))
  nil)
