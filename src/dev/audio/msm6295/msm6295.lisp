;;;; msm6295.lisp - OKI MSM6295 4-channel 4-bit ADPCM voice synthesizer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared arcade voice chip used by CPS-1/CPS-2, Data East, Toaplan, Taito,
;;;; Psikyo, Cave, Raizing and many 16-bit arcade PCBs.
;;;;
;;;; Command protocol:
;;;;   Write with bit 7 = 1: latch 7-bit phrase index (0..127); next write gives
;;;;     bits 7..4 = channel mask (ch 0..3), bits 3..0 = attenuation (0..8).
;;;;     Phrase header at ROM[phrase*8 .. +5]: 3-byte big-endian start & end addresses.
;;;;   Write with bit 7 = 0: stop channels selected by bits 6..3 (bit 3=ch0..bit 6=ch3).
;;;;   Read status: bits 3..0 = active channel busy flags (1 = playing).

(in-package :dev.audio.msm6295)

(declaim (type (simple-array u16 (16)) *msm-vol-tab*)
         (type (simple-array u8 (4)) *msm-active* *msm-nibble* *msm-step-idx* *msm-vol*)
         (type (simple-array u32 (4)) *msm-addr* *msm-end*)
         (type (simple-array s16 (4)) *msm-signal*)
         (type u32 *msm-rom-base* *msm-rom-size*)
         (type u8 *msm-cmd-pending* *msm-phrase*)
         (type s32 *msm-out*)
         (type u64 *msm-writes*))

;; OKI's 12 bits: 49 steps, each a tenth more than the one before
(defadpcm oki
  (:steps (16 11 10 49))
  (:moves -1 -1 -1 -1 2 4 6 8)
  (:delta :parts)
  (:sample -2048 2047))

;; 9-level attenuation table (0dB..-24dB in 3dB steps, fixed-point 256 = 1.0)
(defparameter *msm-vol-tab*
  (make-array 16 :element-type 'u16
              :initial-contents '(256 181 128 91 64 45 32 23 16 0 0 0 0 0 0 0)))

(defparameter *msm-active* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *msm-nibble* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *msm-step-idx* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *msm-vol* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *msm-addr* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *msm-end* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *msm-signal* (make-array 4 :element-type 's16 :initial-element 0))

(defparameter *msm-rom-base* 0)
(defparameter *msm-rom-size* 0)
(defparameter *msm-cmd-pending* 0)
(defparameter *msm-phrase* 0)
(defparameter *msm-out* 0)
(defparameter *msm-writes* 0)

(defun msm-reset ()
  "reset all 4 MSM6295 channels and command state (preserves ROM base/size)"
  (dotimes (ch 4)
    (setf (aref *msm-active* ch) 0
          (aref *msm-nibble* ch) 0
          (aref *msm-step-idx* ch) 0
          (aref *msm-vol* ch) 0
          (aref *msm-addr* ch) 0
          (aref *msm-end* ch) 0
          (aref *msm-signal* ch) 0))
  (setq *msm-cmd-pending* 0 *msm-phrase* 0 *msm-out* 0 *msm-writes* 0)
  nil)

(defun msm-set-rom (base size)
  "point MSM6295 sample ROM reader at guest flat address BASE with byte length SIZE"
  (declare (type u32 base size))
  (setq *msm-rom-base* base *msm-rom-size* size)
  nil)

(defun msm-rom-byte (addr)
  (declare (type u32 addr))
  (let ((a (logand addr #x3FFFF)))
    (declare (type u32 a))
    (if (and (> *msm-rom-size* 0) (< a *msm-rom-size*))
        (mem-read 8 (+ *msm-rom-base* a))
        0)))

(defun msm-read-status ()
  "read MSM6295 status byte (bits 3..0 = active channel flags)"
  (let ((s 0))
    (declare (type u8 s))
    (dotimes (ch 4)
      (when (= (aref *msm-active* ch) 1)
        (setq s (logior s (ash 1 ch)))))
    s))

(defun msm-write (v)
  "write command or parameter byte V to MSM6295"
  (declare (type u8 v))
  (setq *msm-writes* (+ *msm-writes* 1))
  (cond
    ((= *msm-cmd-pending* 1)
     (setq *msm-cmd-pending* 0)
     (let* ((ch-mask (logand (ash v -4) #x0F))
            (vol (logand v #x0F))
            (hdr (* *msm-phrase* 8))
            (start (logand (logior (ash (msm-rom-byte hdr) 16)
                                   (ash (msm-rom-byte (+ hdr 1)) 8)
                                   (msm-rom-byte (+ hdr 2)))
                           #x3FFFF))
            (end (logand (logior (ash (msm-rom-byte (+ hdr 3)) 16)
                                 (ash (msm-rom-byte (+ hdr 4)) 8)
                                 (msm-rom-byte (+ hdr 5)))
                         #x3FFFF)))
       (declare (type u8 ch-mask vol) (type u32 hdr start end))
       (when (and (> *msm-rom-size* 0) (< start end))
         (dotimes (ch 4)
           (when (and (logbitp ch ch-mask) (= (aref *msm-active* ch) 0))
             (setf (aref *msm-active* ch) 1
                   (aref *msm-addr* ch) start
                   (aref *msm-end* ch) end
                   (aref *msm-nibble* ch) 0
                   (aref *msm-signal* ch) 0
                   (aref *msm-step-idx* ch) 0
                   (aref *msm-vol* ch) vol))))))
    ((logbitp 7 v)
     (setq *msm-phrase* (logand v #x7F)
           *msm-cmd-pending* 1))
    (t
     (dotimes (ch 4)
       (when (logbitp (+ ch 3) v)
         (setf (aref *msm-active* ch) 0
               (aref *msm-signal* ch) 0)))))
  nil)

(defvoice msm-channel (ch 4)
  (:while (= (aref *msm-active* ch) 1) :silent)
  (:let (b u8 (msm-rom-byte (aref *msm-addr* ch))))     ; two samples a byte, the high half first
  (:sample (aref *msm-signal* ch)
           (adpcm-decode oki (if (= (aref *msm-nibble* ch) 0) (ash b -4) b) (aref *msm-signal* ch) (aref *msm-step-idx* ch)))
  (:branch (:toggle (aref *msm-nibble* ch) :falling)
           (:set (aref *msm-addr* ch) (+ (aref *msm-addr* ch) 1))
           (:while (> (aref *msm-addr* ch) (aref *msm-end* ch)))
           (:set (aref *msm-active* ch) 0))
  (:wave (aref *msm-signal* ch) (aref *msm-vol-tab* (aref *msm-vol* ch)) :shift -8))

(defsoundchip msm6295 :divider 132 :reset (msm-reset) :step (msm-step) :out ((msm-sample))
  :voices (msm-channel) :latch *msm-out*)
