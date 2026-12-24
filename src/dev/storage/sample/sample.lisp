;;;; sample.lisp - sample block controller: a command that moves a sector by DMA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows a command register and a :w1c done bit. A real controller takes its image from dev.storage.blk.

(in-package :dev.storage.sample)

(defconstant +rf-bad-cmd+ 0)

(defstruct (sample-storage (:include dev))
  (cmd 0 :type u32)
  (status 0 :type u32)
  (lba 0 :type u32)
  (dma-pa 0 :type u32)
  (buf (make-array 512 :element-type 'u8 :initial-element 0) :type (simple-array u8 (512)))
  (io-count 0 :type u64))

(defun transfer (s cmd)
  "1 writes the sector to memory at DMA-PA, 2 reads it from there."
  (declare (type sample-storage s) (type u32 cmd))
  (let ((pa (sample-storage-dma-pa s)))
    (declare (type u64 pa))
    (cond ((= cmd 1)
           (dotimes (i 512) (dev-dma-write8 (+ pa i) (aref (sample-storage-buf s) i))))
          ((= cmd 2)
           (dotimes (i 512) (setf (aref (sample-storage-buf s) i) (dev-dma-read8 (+ pa i)))))
          ((/= cmd 0)
           (dev-refuse s +rf-bad-cmd+ "sample-storage: unknown cmd " (hex cmd 8))))
    (when (<= 1 cmd 2)
      (set-devfield sample-storage status done 1)
      (setf (sample-storage-io-count s) (+ (sample-storage-io-count s) 1)
            (dev-irq s) 1)))
  nil)

(defdevice sample-storage :size #x1000 :lanes t :state (sample-storage s :declared t)
  :rest (dev-read s off)
  :rest-write ((dev-store s off v mask)))

(defdevreg sample-storage cmd    #x00 :write ((transfer s written)))
(defdevreg sample-storage status #x04 :fields ((done 0 1 :w1c))
  :write ((when (= (sample-storage-status s) 0) (setf (dev-irq s) 0))))
(defdevreg sample-storage lba    #x08)
(defdevreg sample-storage dma-pa #x0C)

(define-device-access sample-storage)

(defun sample-storage-reset (s)
  (declare (type sample-storage s))
  (dev-reset s)
  (sample-storage-registers-reset s)
  (setf (sample-storage-io-count s) 0)
  nil)
