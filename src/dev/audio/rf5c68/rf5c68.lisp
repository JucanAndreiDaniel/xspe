;;;; rf5c68.lisp - the Ricoh RF5C68: eight voices that play sign-and-magnitude bytes from 64 KiB of wave RAM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The facts are [MAME]'s src/devices/sound/rf5c68.cpp (docs/refs.md). A step is one sample, at the chip's clock / 384.
;;;; A voice's address has 16 bits of wave RAM and 11 of fraction; the byte FFh sends it to its loop's start, and where
;;;; that is FFh too it stays there and is silent. Registers, chosen by 7's bit 6 for the voice:
;;;;   0 envelope, 1 pan (left in bits 0-3, right in 4-7), 2-3 the step (5.11), 4-5 the loop's start, 6 the start >> 8,
;;;;   7 control (bit 7 the chip on; with bit 6 the voice in bits 0-2, else the wave bank in bits 0-3),
;;;;   8 the voices' switches, 0 = on
;;;; Not built: the interrupt at a 4 KiB boundary that a board takes from it, and the read-back of an address that the
;;;; later RF5C164 has.

(in-package :dev.audio.rf5c68)

(declaim (type (simple-array u8 (#x10000)) *rf-ram*)
         (type (simple-array u8 (8)) *rf-env* *rf-pan* *rf-start* *rf-on*)
         (type (simple-array u16 (8)) *rf-pitch* *rf-loop*)
         (type (simple-array u32 (8)) *rf-addr*)
         (type (simple-array s16 (8)) *rf-data*)
         (type u8 *rf-enable* *rf-voice* *rf-bank*)
         (type s32 *rf-out-l* *rf-out-r*))

(defparameter *rf-ram* (make-array #x10000 :element-type 'u8 :initial-element #xFF))
(defparameter *rf-env* (make-array 8 :element-type 'u8 :initial-element 0))
(defparameter *rf-pan* (make-array 8 :element-type 'u8 :initial-element 0))
(defparameter *rf-start* (make-array 8 :element-type 'u8 :initial-element 0))
(defparameter *rf-on* (make-array 8 :element-type 'u8 :initial-element 0))
(defparameter *rf-pitch* (make-array 8 :element-type 'u16 :initial-element 0))
(defparameter *rf-loop* (make-array 8 :element-type 'u16 :initial-element 0))
(defparameter *rf-addr* (make-array 8 :element-type 'u32 :initial-element 0))
;; the sample that a voice holds: the byte's magnitude with its sign
(defparameter *rf-data* (make-array 8 :element-type 's16 :initial-element 0))
(defparameter *rf-enable* 0)
(defparameter *rf-voice* 0)
(defparameter *rf-bank* 0)
(defparameter *rf-out-l* 0)
(defparameter *rf-out-r* 0)

(defun rf5c68-reset ()
  "power on: wave RAM all FFh, every voice off ([MAME] src/mame/fujitsu/fmtowns.cpp:2515-2516 for the RAM)"
  (dotimes (i #x10000) (setf (aref *rf-ram* i) #xFF))
  (dotimes (ch 8)
    (setf (aref *rf-env* ch) 0 (aref *rf-pan* ch) 0 (aref *rf-start* ch) 0 (aref *rf-on* ch) 0
          (aref *rf-pitch* ch) 0 (aref *rf-loop* ch) 0 (aref *rf-addr* ch) 0 (aref *rf-data* ch) 0))
  (setq *rf-enable* 0 *rf-voice* 0 *rf-bank* 0 *rf-out-l* 0 *rf-out-r* 0)
  nil)

(defun rf-fetch (ch)
  "the sample at voice CH's address into *RF-DATA*; the address then moves on"
  (declare (type u8 ch))
  (let ((b (aref *rf-ram* (logand (ash (aref *rf-addr* ch) -11) #xFFFF))))
    (declare (type u8 b))
    (when (= b #xFF)
      (setf (aref *rf-addr* ch) (ash (aref *rf-loop* ch) 11))
      (setq b (aref *rf-ram* (aref *rf-loop* ch))))
    (if (= b #xFF)
        (setf (aref *rf-data* ch) 0)
        (progn
          (setf (aref *rf-addr* ch) (wrap 32 (+ (aref *rf-addr* ch) (aref *rf-pitch* ch))))
          (setf (aref *rf-data* ch) (if (logbitp 7 b) (logand b #x7F) (- 0 (logand b #x7F))))))
    nil))

(defun rf-scaled (data vol)
  "DATA at VOL (envelope times pan), 5 bits dropped from the magnitude"
  (declare (type s32 data vol))
  (if (< data 0)
      (- 0 (ash (* (- 0 data) vol) -5))
      (ash (* data vol) -5)))

(defvoice rf-channel (ch 8)
  (:while (and (= *rf-enable* 1) (= (aref *rf-on* ch) 1)) :silent)
  (:sample (aref *rf-data* ch) (rf-fetch ch))
  (:level (rf-scaled (aref *rf-data* ch) (* (logand (aref *rf-pan* ch) #x0F) (aref *rf-env* ch)))
          (rf-scaled (aref *rf-data* ch) (* (ash (aref *rf-pan* ch) -4) (aref *rf-env* ch)))))

(defun rf-output (sum)
  "the RF5C68 gives 10 bits of the 16: the 6 low ones are dropped, then the sum is held within 16 bits"
  (declare (type s32 sum))
  (max -32768 (min 32767 (logand sum -64))))

(defun rf5c68-step ()
  "one sample of the eight voices"
  (let ((l 0) (r 0))
    (declare (type s32 l r))
    (voices-sound (rf-channel) l r)
    (setq *rf-out-l* (rf-output l) *rf-out-r* (rf-output r)))
  nil)

(defun rf5c68-left () *rf-out-l*)
(defun rf5c68-right () *rf-out-r*)

(defsoundchip rf5c68 :divider 384 :reset (rf5c68-reset) :step (rf5c68-step) :out ((rf5c68-left) (rf5c68-right)))

(defun rf-home (ch)
  "voice CH's address at its start"
  (declare (type u8 ch))
  (setf (aref *rf-addr* ch) (ash (aref *rf-start* ch) 19))
  nil)

;; the registers, written alone; 0 to 6 are the voice's that 7 chose
(defdevice rf-reg :size 16 :width 8)
(defdevreg rf-reg envelope  0 :access :wo :place (aref *rf-env* *rf-voice*))
(defdevreg rf-reg pan       1 :access :wo :place (aref *rf-pan* *rf-voice*))
(defdevreg rf-reg step-low  2 :access :wo :place (ldb (byte 8 0) (aref *rf-pitch* *rf-voice*)))
(defdevreg rf-reg step-high 3 :access :wo :place (ldb (byte 8 8) (aref *rf-pitch* *rf-voice*)))
(defdevreg rf-reg loop-low  4 :access :wo :place (ldb (byte 8 0) (aref *rf-loop* *rf-voice*)))
(defdevreg rf-reg loop-high 5 :access :wo :place (ldb (byte 8 8) (aref *rf-loop* *rf-voice*)))
(defdevreg rf-reg start     6 :access :wo :place (aref *rf-start* *rf-voice*)
  :write ((when (= (aref *rf-on* *rf-voice*) 0) (rf-home *rf-voice*))))
(defdevreg rf-reg control   7 :access :wo :keep 0
  :write ((setq *rf-enable* (ash v -7))
          (if (logbitp 6 v)
              (setq *rf-voice* (logand v 7))
              (setq *rf-bank* (logand v #x0F)))))
(defdevreg rf-reg switches  8 :access :wo :keep 0
  :write ((dotimes (ch 8)
            (setf (aref *rf-on* ch) (if (logbitp ch v) 0 1))
            (when (= (aref *rf-on* ch) 0) (rf-home ch)))))
(define-device-access rf-reg :write rf5c68-write)

(defun rf5c68-mem-read (off)
  "the byte at OFF (0..FFFh) of the wave bank"
  (declare (type u32 off))
  (aref *rf-ram* (logior (ash *rf-bank* 12) (logand off #xFFF))))

(defun rf5c68-mem-write (off v)
  (declare (type u32 off) (type u8 v))
  (setf (aref *rf-ram* (logior (ash *rf-bank* 12) (logand off #xFFF))) v)
  nil)
