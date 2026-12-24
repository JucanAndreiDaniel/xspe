;;;; sample.lisp - sample GPU block: registers into the abstract graphics state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows rendering through core's GFX state alone; no host graphics API.

(in-package :dev.gpu.sample)

(defconstant +rf-bad-cmd+ 0)

;; the draw state, and one as it is at power-on, from which a reset fills it: a state is made once, never in a call
(defparameter *gpu-gfx* (make-gfx))
(defparameter *gpu-gfx-fresh* (make-gfx))

(defstruct (sample-gpu (:include dev))
  (cmd 0 :type u32)
  (status 0 :type u32)
  (width 0 :type u32)
  (height 0 :type u32)
  (vtx-count 0 :type u32)
  (draws 0 :type u64))

(defun sample-gpu-done (g)
  (declare (type sample-gpu g))
  (set-devfield sample-gpu status done 1)
  (setf (dev-irq g) 1)
  nil)

(defun sample-gpu-command (g cmd)
  "1 clears the target, 2 draws a triangle list."
  (declare (type sample-gpu g) (type u32 cmd))
  (let ((st *gpu-gfx*))
    (cond ((= cmd 1)
           (gfx-clear st 1 0 0.0 0.0 0.0 1.0 1.0 0
                      0 0 (max 1 (sample-gpu-width g)) (max 1 (sample-gpu-height g)))
           (sample-gpu-done g))
          ((= cmd 2)
           (setf (gfx-ref st primitive topology) (gfx-code topology triangle-list))
           (gfx-draw st (gfx-code draw-kind direct) (sample-gpu-vtx-count g) 1 0 0 0)
           (setf (sample-gpu-draws g) (+ (sample-gpu-draws g) 1))
           (sample-gpu-done g))
          ((/= cmd 0)
           (dev-refuse g +rf-bad-cmd+ "sample-gpu: unknown cmd " (hex cmd 8)))))
  nil)

(defdevice sample-gpu :size #x1000 :lanes t :state (sample-gpu g :declared t)
  :rest (dev-read g off)
  :rest-write ((dev-store g off v mask)))

(defdevreg sample-gpu cmd       #x00 :write ((sample-gpu-command g written)))
(defdevreg sample-gpu status    #x04 :fields ((done 0 1 :w1c))
  :write ((when (= (sample-gpu-status g) 0) (setf (dev-irq g) 0))))
(defdevreg sample-gpu width     #x08)
(defdevreg sample-gpu height    #x0C)
(defdevreg sample-gpu vtx-count #x10)

(define-device-access sample-gpu)

(defun sample-gpu-reset (g)
  (declare (type sample-gpu g))
  (dev-reset g)
  (sample-gpu-registers-reset g)
  (gfx-copy-state *gpu-gfx* *gpu-gfx-fresh*)
  (setf (sample-gpu-draws g) 0)
  nil)
