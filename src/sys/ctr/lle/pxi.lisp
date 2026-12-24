;;;; pxi.lisp - Bidirectional PXI between ARM9 (#x10008000) and ARM11 (#x10163000).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ctr.lle)

(declaim (type u32 *pxi-sync9* *pxi-sync11* *pxi-cnt9* *pxi-cnt11*)
         (type (simple-array u32 (16)) *pxi-f9to11* *pxi-f11to9*)
         (type u8 *pxi-9r* *pxi-9w* *pxi-9n* *pxi-11r* *pxi-11w* *pxi-11n*))

(defparameter *pxi-sync9*  0)
(defparameter *pxi-sync11* 0)
(defparameter *pxi-cnt9*   #x0101)
(defparameter *pxi-cnt11*  #x0101)
(defparameter *pxi-f9to11* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *pxi-f11to9* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *pxi-9r*  0)
(defparameter *pxi-9w*  0)
(defparameter *pxi-9n*  0)
(defparameter *pxi-11r* 0)
(defparameter *pxi-11w* 0)
(defparameter *pxi-11n* 0)

(defun pxi-reset ()
  (setq *pxi-sync9* 0 *pxi-sync11* 0 *pxi-cnt9* #x0101 *pxi-cnt11* #x0101
        *pxi-9r* 0 *pxi-9w* 0 *pxi-9n* 0
        *pxi-11r* 0 *pxi-11w* 0 *pxi-11n* 0)
  (dotimes (i 16)
    (setf (aref *pxi-f9to11* i) 0 (aref *pxi-f11to9* i) 0))
  nil)

(defun pxi-cnt-value (ctrl send-n recv-n)
  (declare (type u32 ctrl) (type u8 send-n recv-n))
  (logior (logand ctrl #xC404)
          (if (= send-n 0) 1 0)
          (if (= send-n 16) 2 0)
          (if (= recv-n 0) #x100 0)
          (if (= recv-n 16) #x200 0)))

(defun pxi-pulse-irq11 (id)
  "Latch one-shot PXI sync SPI via GICD_ISPENDR so it is not lost on level-mode default."
  (declare (type u32 id))
  (gic-dist-write *gic* 0 0 (+ #x200 (ash (ash id -5) 2)) (ash 1 (logand id 31)) #xFFFFFFFF)
  (gic-sync-arm11)
  nil)

(defun pxi-sync-irq11 ()
  (lle-irq11 #x52 (if (and (logbitp 2 *pxi-cnt11*) (= *pxi-11n* 0)) 1 0))
  (lle-irq11 #x53 (if (and (logbitp 15 *pxi-cnt11*) (logbitp 10 *pxi-cnt11*) (> *pxi-9n* 0)) 1 0))
  nil)

(defun pxi9-recv ()
  "the next word of the other side's FIFO; an empty one is an error"
  (if (> *pxi-11n* 0)
      (let ((v (aref *pxi-f11to9* *pxi-11r*)))
        (declare (type u32 v))
        (setq *pxi-11r* (logand (+ *pxi-11r* 1) 15)
              *pxi-11n* (- *pxi-11n* 1))
        (when (and (= *pxi-11n* 0) (logbitp 2 *pxi-cnt11*))
          (lle-irq11 #x52 1))
        v)
      (progn (setq *pxi-cnt9* (logior *pxi-cnt9* #x4000)) 0)))

(defun pxi11-recv ()
  "the next word of the other side's FIFO; an empty one is an error"
  (if (> *pxi-9n* 0)
      (let ((v (aref *pxi-f9to11* *pxi-9r*)))
        (declare (type u32 v))
        (setq *pxi-9r* (logand (+ *pxi-9r* 1) 15)
              *pxi-9n* (- *pxi-9n* 1))
        (when (= *pxi-9n* 0)
          (lle-irq11 #x53 0)
          (when (logbitp 2 *pxi-cnt9*)
            (lle-irq9 13)))
        v)
      (progn (setq *pxi-cnt11* (logior *pxi-cnt11* #x4000)) 0)))

;; The two sides' windows: the same four registers. An access of a byte or a half takes its lanes of a register, and a
;; read of any of RECV's takes the word.

;; SEND-EMPTY to RECV-FULL are of the two FIFOs as they stand. CLEAR-SEND empties this side's. Bits 0 and 8 of the
;; stored word are as the reset left them and are never read.
(defdevice pxi9 :size 16 :order :le :lanes t)
;; Byte 1 written goes to the other side's byte 0; bit 31 is this side's enable of its own interrupt. Bits 29 and 30
;; raise the other side's, where that side's bit 31 is set.
(defdevreg pxi9 sync #x0 :place *pxi-sync9*
  :fields ((from-other 0 8 :ro)
           (to-other 8 8)
           (irq50 29 1 :act ((when (logbitp 31 *pxi-sync11*) (pxi-pulse-irq11 #x50))))
           (irq51 30 1 :act ((when (logbitp 31 *pxi-sync11*) (pxi-pulse-irq11 #x51))))
           (enable 31))
  :write ((when (/= (logand mask #xFF00) 0)
            (setq *pxi-sync11* (logior (logandc2 *pxi-sync11* #xFF) (ldb (byte 8 8) written))))))
(defdevreg pxi9 cnt  #x4 :place *pxi-cnt9* :read (pxi-cnt-value *pxi-cnt9* *pxi-9n* *pxi-11n*)
  :fields ((reset-bit-0 0 1 :ro)
           (send-empty-irq 2)
           (clear-send 3 1 :act ((setq *pxi-9r* 0 *pxi-9w* 0 *pxi-9n* 0) (lle-irq11 #x53 0)))
           (reset-bit-8 8 1 :ro)
           (recv-not-empty-irq 10)
           (error 14 1 :w1c)
           (enable 15))
  :write ((when (and (logbitp 2 *pxi-cnt9*) (= *pxi-9n* 0)) (lle-irq9 13))
          (when (and (logbitp 10 *pxi-cnt9*) (> *pxi-11n* 0)) (lle-irq9 14))))
(defdevreg pxi9 send #x8 :access :wo :keep 0
  :write ((when (logbitp 15 *pxi-cnt9*)
            (if (< *pxi-9n* 16)
                (progn
                  (setf (aref *pxi-f9to11* *pxi-9w*) v)
                  (setq *pxi-9w* (logand (+ *pxi-9w* 1) 15)
                        *pxi-9n* (+ *pxi-9n* 1))
                  (when (and (logbitp 15 *pxi-cnt11*) (logbitp 10 *pxi-cnt11*))
                    (lle-irq11 #x53 1)))
                (setq *pxi-cnt9* (logior *pxi-cnt9* #x4000))))))
(defdevreg pxi9 recv #xC :access :ro :read (pxi9-recv) :read-acts t)
(define-device-access pxi9 :read pxi9-register-read :write pxi9-register-write :parts (pxi9-part-read pxi9-part-write))

(defdevice pxi11 :size 16 :order :le :lanes t)
(defdevreg pxi11 sync #x0 :place *pxi-sync11*
  :fields ((from-other 0 8 :ro)
           (to-other 8 8)
           (irq9 30 1 :act ((when (logbitp 31 *pxi-sync9*) (lle-irq9 12))))
           (enable 31))
  :write ((when (/= (logand mask #xFF00) 0)
            (setq *pxi-sync9* (logior (logandc2 *pxi-sync9* #xFF) (ldb (byte 8 8) written))))))
(defdevreg pxi11 cnt  #x4 :place *pxi-cnt11* :read (pxi-cnt-value *pxi-cnt11* *pxi-11n* *pxi-9n*)
  :fields ((reset-bit-0 0 1 :ro)
           (send-empty-irq 2)
           (clear-send 3 1 :act ((setq *pxi-11r* 0 *pxi-11w* 0 *pxi-11n* 0)))
           (reset-bit-8 8 1 :ro)
           (recv-not-empty-irq 10)
           (error 14 1 :w1c)
           (enable 15))
  :write ((pxi-sync-irq11)))
(defdevreg pxi11 send #x8 :access :wo :keep 0
  :write ((when (logbitp 15 *pxi-cnt11*)
            (if (< *pxi-11n* 16)
                (progn
                  (setf (aref *pxi-f11to9* *pxi-11w*) v)
                  (setq *pxi-11w* (logand (+ *pxi-11w* 1) 15)
                        *pxi-11n* (+ *pxi-11n* 1))
                  (lle-irq11 #x52 0)
                  (when (and (logbitp 15 *pxi-cnt9*) (logbitp 10 *pxi-cnt9*))
                    (lle-irq9 14)))
                (setq *pxi-cnt11* (logior *pxi-cnt11* #x4000))))))
(defdevreg pxi11 recv #xC :access :ro :read (pxi11-recv) :read-acts t)
(define-device-access pxi11 :read pxi11-register-read :write pxi11-register-write :parts (pxi11-part-read pxi11-part-write))

(defun pxi-read (arm9-p addr width)
  (declare (type u8 arm9-p width) (type u32 addr))
  (if (= arm9-p 1)
      (pxi9-part-read addr width)
      (pxi11-part-read addr width)))

(defun pxi-write (arm9-p addr val width)
  (declare (type u8 arm9-p width) (type u32 addr val))
  (case (logand addr #xC)
    (#x0 (let* ((shift (* (logand addr 3) 8))
                (mask (case width (1 #xFF) (2 #xFFFF) (t #xFFFFFFFF))))
           (declare (type u32 shift mask))
           (let ((w (wrap 32 (ash (logand val mask) shift))) (lanes (wrap 32 (ash mask shift))))
             (declare (type u32 w lanes))
             (if (= arm9-p 1)
                 (pxi9-register-write 0 w lanes)
                 (pxi11-register-write 0 w lanes)))))
    ;; SEND takes the value as it is, whatever the access's width and byte
    (#x8 (if (= arm9-p 1)
             (pxi9-register-write addr val #xFFFFFFFF)
             (pxi11-register-write addr val #xFFFFFFFF)))
    (t (if (= arm9-p 1)
           (pxi9-part-write addr width val)
           (pxi11-part-write addr width val))))
  nil)
