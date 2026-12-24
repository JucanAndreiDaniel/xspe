;;;; sample.lisp - sample coprocessor: a command doorbell and a descriptor in memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows an :act bit that starts the work, a :w1c done bit that lowers the line, and plain registers.
;;;; A programmable coprocessor belongs in src/isa/.

(in-package :dev.coproc.sample)

(defconstant +rf-bad-op+ 0)

(defstruct (sample-coproc (:include dev))
  (status 0 :type u32)
  (desc-lo 0 :type u32)
  (desc-hi 0 :type u32)
  (result 0 :type u32)
  (irq-en 0 :type u32)
  (jobs 0 :type u64))

(defdevice sample-coproc :size #x1000 :lanes t :state (sample-coproc c :declared t)
  :rest (dev-read c off)
  :rest-write ((dev-store c off v mask)))

(defdevreg sample-coproc cmd     #x00 :access :wo :fields ((go 0 1 :act ((run-job c)))))
(defdevreg sample-coproc status  #x04 :fields ((done 0 1 :w1c))
  :write ((when (= (sample-coproc-status c) 0) (setf (dev-irq c) 0))))
(defdevreg sample-coproc desc-lo #x08)
(defdevreg sample-coproc desc-hi #x0C)
(defdevreg sample-coproc result  #x10 :access :ro)
(defdevreg sample-coproc irq-en  #x14 :fields ((on 0)))

(defun run-job (c)
  "The descriptor is four words: operation, two operands, the answer."
  (declare (type sample-coproc c))
  (let* ((pa (logior (sample-coproc-desc-lo c) (ash (sample-coproc-desc-hi c) 32)))
         (op (dev-dma-read32 pa))
         (a (dev-dma-read32 (+ pa 4)))
         (b (dev-dma-read32 (+ pa 8))))
    (declare (type u64 pa) (type u32 op a b))
    (cond ((= op 1)
           (setf (sample-coproc-result c) (wrap 32 (+ a b)))
           (dev-dma-write32 (+ pa 12) (sample-coproc-result c)))
          (t
           (dev-refuse c +rf-bad-op+ "sample-coproc: unknown op " (hex op 8))))
    (setf (sample-coproc-jobs c) (+ (sample-coproc-jobs c) 1))
    (set-devfield sample-coproc status done 1)
    (when (= (sample-coproc-irq-en c) 1)
      (setf (dev-irq c) 1)))
  nil)

(define-device-access sample-coproc)

(defun sample-coproc-reset (c)
  (declare (type sample-coproc c))
  (dev-reset c)
  (sample-coproc-registers-reset c)
  (setf (sample-coproc-jobs c) 0)
  nil)
