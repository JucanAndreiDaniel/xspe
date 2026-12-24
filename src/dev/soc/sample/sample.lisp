;;;; sample.lisp - sample SoC: two blocks behind windows of one device.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows rows of registers (:count) that belong to the sub-blocks: they go through the block's own read and write, never
;;;; into its storage, so that a write there does what the block does. The blocks' lines are ORed into the SoC's.

(in-package :dev.soc.sample)

(defstruct (sample-soc (:include dev))
  (sys (make-dev) :type dev)
  (dma (make-dev) :type dev))

(defun gather-irq (s)
  (declare (type sample-soc s))
  (setf (dev-irq s) (if (/= (logior (dev-irq (sample-soc-sys s)) (dev-irq (sample-soc-dma s))) 0) 1 0))
  nil)

(defdevice sample-soc :size #x10000 :lanes t :state (sample-soc s :declared t)
  :rest (dev-read s off)
  :rest-write ((dev-store s off v mask) (gather-irq s)))

(defdevreg sample-soc sys-block (#x0000 :count 1024) :keep 0 :read (dev-read (sample-soc-sys s) (* 4 i))
  :write ((dev-store (sample-soc-sys s) (* 4 i) written mask) (gather-irq s)))
(defdevreg sample-soc dma-block (#x1000 :count 1024) :keep 0 :read (dev-read (sample-soc-dma s) (* 4 i))
  :write ((dev-store (sample-soc-dma s) (* 4 i) written mask) (gather-irq s)))

(define-device-access sample-soc)

(defun sample-soc-reset (s)
  (declare (type sample-soc s))
  (dev-reset s)
  (dev-reset (sample-soc-sys s))
  (dev-reset (sample-soc-dma s))
  (setf (dev-reg (sample-soc-sys s) 0) #x534F4330)                        ; the SoC's ID, "SOC0"
  nil)
