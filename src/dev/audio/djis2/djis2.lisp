;;;; djis2.lisp - DJI Sparrow 2 CEVA-X controller, CPM DMA, and 4-channel core:audio mixer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.audio.djis2)

(defconstant +djis2-reg-id+ #x00)
(defconstant +djis2-reg-ctrl+ #x04)
(defconstant +djis2-reg-pdma-ext+ #x08)
(defconstant +djis2-reg-pdma-int+ #x0C)
(defconstant +djis2-reg-pdma-ctrl+ #x10)
(defconstant +djis2-reg-ddma-ext+ #x1C)
(defconstant +djis2-reg-ddma-int+ #x20)
(defconstant +djis2-reg-ddma-ctrl+ #x24)
(defconstant +djis2-reg-irq-stat+ #x30)
(defconstant +djis2-reg-irq-mask+ #x34)
(defconstant +djis2-reg-rate+ #x40)
(defconstant +djis2-reg-master-gain+ #x44)
(defconstant +djis2-ch-base+ #x50)
(defconstant +djis2-id-value+ #x4500131F)
(defconstant +djis2-rf-unimpl+ 0)

(defaudbank djis2-ch 4 dch-)

(defstruct (djis2 (:include dev) (:conc-name djis2-))
  (voices (make-djis2-ch) :type djis2-ch)
  (pmem (make-array 262144 :element-type '(unsigned-byte 8) :initial-element 0)
        :type (simple-array (unsigned-byte 8) (262144)))
  (dmem (make-array 524288 :element-type '(unsigned-byte 8) :initial-element 0)
        :type (simple-array (unsigned-byte 8) (524288)))
  (ctrl 0 :type u32)
  (pdma-ext 0 :type u32)
  (pdma-int 0 :type u32)
  (pdma-ctrl 0 :type u32)
  (ddma-ext 0 :type u32)
  (ddma-int 0 :type u32)
  (ddma-ctrl 0 :type u32)
  (irq-stat 0 :type u32)
  (irq-mask 0 :type u32)
  (rate 48000 :type u32)
  (master-gain 32767 :type s32)
  (ch-ctrl (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
           :type (simple-array (unsigned-byte 32) (4)))
  (ch-base (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
           :type (simple-array (unsigned-byte 32) (4)))
  (ch-len (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
          :type (simple-array (unsigned-byte 32) (4)))
  (ch-pos (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
          :type (simple-array (unsigned-byte 32) (4)))
  (ch-gain (make-array 4 :element-type '(signed-byte 32) :initial-element 32767)
           :type (simple-array (signed-byte 32) (4)))
  (last-out 0 :type s32)
  (samples-out 0 :type u32))

(defun djis2-sync-irq (d)
  (declare (type djis2 d))
  (setf (dev-irq d)
        (if (/= (logand (djis2-irq-stat d) (djis2-irq-mask d)) 0) 1 0))
  nil)

(defmacro djis2-dma-done (ctrl irq)
  "the DMA's start bit reads 0 again and IRQ's bit is raised"
  `(progn (setf (devreg djis2-reg ,ctrl) (logand v (lognot (ash 1 29))))
          (setf (djis2-irq-stat d) (logior (djis2-irq-stat d) ,irq))
          (djis2-sync-irq d)))
;; 32-bit registers at every fourth address of a 4 KiB window, a write may have a byte mask
(defdevice djis2-reg :size #x1000 :width 32 :lanes t :state (djis2 d :declared t)
  :rest (progn (dev-refuse d +djis2-rf-unimpl+ "djis2: unsupported register read") 0)
  :rest-write ((dev-refuse d +djis2-rf-unimpl+ "djis2: unsupported register write")))
(defdevreg djis2-reg id #x00 :access :ro :read +djis2-id-value+
  :write ((dev-refuse d +djis2-rf-unimpl+ "djis2: unsupported register write")))
;; bit 1 resets the device
(defdevreg djis2-reg ctrl #x04
  :write ((when (logbitp 1 v)
            (djis2-reset d)
            (setf (djis2-ctrl d) (logand v (lognot 2))))))
(defdevreg djis2-reg pdma-ext #x08)
(defdevreg djis2-reg pdma-int #x0C)
;; bits 15..0: that many bytes from ext to pmem, at once
(defdevreg djis2-reg pdma-ctrl #x10
  :write ((let ((ext (djis2-pdma-ext d)) (ia (djis2-pdma-int d)) (pmem (djis2-pmem d)))
            (dotimes (i (logand v #xFFFF))
              (setf (aref pmem (logand (+ ia i) #x3FFFF)) (mem-read 8 (+ ext i)))))
          (djis2-dma-done pdma-ctrl 1)))
(defdevreg djis2-reg ddma-ext #x1C)
(defdevreg djis2-reg ddma-int #x20)
;; bit 30: from dmem to ext, else from ext to dmem
(defdevreg djis2-reg ddma-ctrl #x24
  :write ((let ((ext (djis2-ddma-ext d)) (ia (djis2-ddma-int d)) (dmem (djis2-dmem d)) (n (logand v #xFFFF)))
            (if (logbitp 30 v)
                (dotimes (i n)
                  (mem-write 8 (+ ext i) (aref dmem (logand (+ ia i) #x7FFFF))))
                (dotimes (i n)
                  (setf (aref dmem (logand (+ ia i) #x7FFFF)) (mem-read 8 (+ ext i))))))
          (djis2-dma-done ddma-ctrl 2)))
(defdevreg djis2-reg irq-stat #x30 :fields ((pending 0 32 :w1c)) :write ((djis2-sync-irq d)))
(defdevreg djis2-reg irq-mask #x34 :write ((djis2-sync-irq d)))
(defdevreg djis2-reg rate #x40 :reset 48000)
(defdevreg djis2-reg master-gain #x44 :keep #x7FFF :reset 32767 :read (wrap 32 (djis2-master-gain d)))
;; the four channels, 16 bytes each; a write of the control starts the sound again
(defdevreg djis2-reg ch-ctrl (#x50 :count 4 :stride 16) :write ((setf (aref (djis2-ch-pos d) i) 0)))
(defdevreg djis2-reg ch-base (#x54 :count 4 :stride 16))
(defdevreg djis2-reg ch-len  (#x58 :count 4 :stride 16))
(defdevreg djis2-reg ch-gain (#x5C :count 4 :stride 16) :keep #x7FFF :reset 32767
  :read (wrap 32 (aref (djis2-ch-gain d) i)))
(define-device-access djis2-reg)

(defun djis2-reset (d)
  (declare (type djis2 d))
  (dev-reset d)
  (djis2-reg-registers-reset d)
  (setf (djis2-last-out d) 0
        (djis2-samples-out d) 0)
  (dotimes (ch 4)
    (setf (aref (djis2-ch-pos d) ch) 0
          (aref (dch-phase (djis2-voices d)) ch) 0
          (aref (dch-out (djis2-voices d)) ch) 0))
  (dotimes (i 262144) (setf (aref (djis2-pmem d) i) 0))
  (dotimes (i 524288) (setf (aref (djis2-dmem d) i) 0))
  nil)

(defun djis2-read32 (d off)
  (declare (type djis2 d) (type u32 off))
  (djis2-reg-read d off))

(defun djis2-write32 (d off v &optional (mask #xFFFFFFFF))
  (declare (type djis2 d) (type u32 off v mask))
  (djis2-reg-write d off v mask)
  nil)

(defun djis2-raise-trap3 (d)
  (declare (type djis2 d))
  (setf (djis2-irq-stat d) (logior (djis2-irq-stat d) 8))
  (djis2-sync-irq d)
  nil)

;;; ---- the four voices: signed 16-bit PCM from DMEM, one sample a frame ----------------------------------

(defun djis2-fetch (d ch)
  "channel CH's sample at its position in DMEM"
  (declare (type djis2 d) (type u32 ch))
  (let ((a (logand (+ (aref (djis2-ch-base d) ch) (* (aref (djis2-ch-pos d) ch) 2)) #x7FFFF))
        (dmem (djis2-dmem d)))
    (declare (type u32 a))
    (sext 16 (logior (aref dmem a) (ash (aref dmem (logand (+ a 1) #x7FFFF)) 8)))))

;; control: bit 0 runs, bit 1 loops; the end of a channel that does not loop raises IRQ_FRAME
(defvoice djis2-voice (ch 4)
  (:while (and (logbitp 0 (aref (djis2-ch-ctrl d) ch)) (> (aref (djis2-ch-len d) ch) 0)) :silent)
  (:sample (aref (dch-out (djis2-voices d)) ch) (setf (aref (dch-out (djis2-voices d)) ch) (djis2-fetch d ch)))
  (:wave (aref (dch-out (djis2-voices d)) ch) (aref (djis2-ch-gain d) ch) :shift -15)   ; the Q15 gain
  (:set (aref (dch-out (djis2-voices d)) ch)                                           ; what the channel gave
        (aud-q15 (aref (dch-out (djis2-voices d)) ch) (aref (djis2-ch-gain d) ch)))
  (:every (aref (djis2-ch-len d) ch) :up (aref (djis2-ch-pos d) ch))
  (:while (not (logbitp 1 (aref (djis2-ch-ctrl d) ch))))
  (:set (aref (djis2-ch-ctrl d) ch) (logand (aref (djis2-ch-ctrl d) ch) (lognot 1)))
  (:do (setf (djis2-irq-stat d) (logior (djis2-irq-stat d) 4))))

(defun djis2-tick (d &optional (frames 1))
  "Advance FRAMES PCM frames, mixing enabled DMEM channels via core AUD-Q15 / AUD-SAT16."
  (declare (type djis2 d) (type u32 frames))
  (when (= (logand (djis2-ctrl d) 1) 0)
    (setf (djis2-last-out d) 0)
    (return-from djis2-tick 0))
  (let ((out 0))
    (declare (type s32 out))
    (dotimes (f frames)
      (let ((acc 0))
        (declare (type s32 acc))
        (voices-sound (djis2-voice) acc)
        (setq out (aud-sat16 (aud-q15 acc (djis2-master-gain d))))
        (setf (djis2-last-out d) out
              (djis2-samples-out d) (+ (djis2-samples-out d) 1))))
    (djis2-sync-irq d)
    out))
