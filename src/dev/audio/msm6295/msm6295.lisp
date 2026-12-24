;;;; msm6295.lisp - OKI MSM6295 4-channel 4-bit ADPCM voice synthesizer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared arcade voice chip used by CPS-1/CPS-2, Data East, Toaplan, Taito,
;;;; Psikyo, Cave, Raizing and many 16-bit arcade PCBs.
;;;;
;;;; Commands: MSM-COMMAND, below. Phrase header at ROM[phrase*8 .. +5]: 3-byte big-endian start & end addresses.
;;;; Read status: bits 3..0 = active channel busy flags (1 = playing).

(in-package :dev.audio.msm6295)

(declaim (type (simple-array u16 (16)) *msm-vol-tab*)
         (type (simple-array u8 (4)) *msm-active* *msm-nibble* *msm-step-idx* *msm-vol*)
         (type (simple-array u32 (4)) *msm-addr* *msm-end*)
         (type (simple-array s16 (4)) *msm-signal*)
         (type u32 *msm-rom-base* *msm-rom-size*)
         (type (simple-array u8 (2)) *msm-cmd*)
         (type u32 *msm-cmd-pending* *msm-cmd-at*)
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
;; a command's bytes, how many are still to come, and the next one's number
(defparameter *msm-cmd* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *msm-cmd-pending* 0)
(defparameter *msm-cmd-at* 0)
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
  (dotimes (k 2) (setf (aref *msm-cmd* k) 0))
  (setq *msm-cmd-pending* 0 *msm-cmd-at* 0 *msm-out* 0 *msm-writes* 0)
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

(defun msm-rom-address (at)
  "the sample address in the three bytes at AT of the ROM, the high one first"
  (declare (type u32 at))
  (logand (logior (ash (msm-rom-byte at) 16) (ash (msm-rom-byte (+ at 1)) 8) (msm-rom-byte (+ at 2))) #x3FFFF))

(defcommands msm-command
  :width 8 :word (aref *msm-cmd* 0) :left *msm-cmd-pending* :at *msm-cmd-at* :items ((k) (aref *msm-cmd* k))
  :doc "the bytes written to the chip")

(definsn msm-command play "1 phrase:7 channels:4 attenuation:4"
  (:doc "each of the CHANNELS that is silent plays the phrase; ATTENUATION is 0 to 8")
  (let ((start (msm-rom-address (* phrase 8))) (end (msm-rom-address (+ (* phrase 8) 3))))
    (declare (type u32 start end))
    (when (and (> *msm-rom-size* 0) (< start end))
      (dotimes (ch 4)
        (when (and (logbitp ch channels) (= (aref *msm-active* ch) 0))
          (setf (aref *msm-active* ch) 1
                (aref *msm-addr* ch) start
                (aref *msm-end* ch) end
                (aref *msm-nibble* ch) 0
                (aref *msm-signal* ch) 0
                (aref *msm-step-idx* ch) 0
                (aref *msm-vol* ch) attenuation))))))

(definsn msm-command stop "0 channels:4 ---" (:doc "the CHANNELS stop")
  (dotimes (ch 4)
    (when (logbitp ch channels)
      (setf (aref *msm-active* ch) 0
            (aref *msm-signal* ch) 0))))

(define-commands msm-command :take msm-take)

(defun msm-write (v)
  "write command or parameter byte V to MSM6295"
  (declare (type u8 v))
  (setq *msm-writes* (+ *msm-writes* 1))
  (msm-take v)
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
