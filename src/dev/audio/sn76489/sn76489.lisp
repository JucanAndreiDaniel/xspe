;;;; sn76489.lisp - Texas Instruments SN76489 / SN76496 Programmable Sound Generator, and Sega's of the same registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared DCSG used by ColecoVision, SG-1000/SC-3000, Sega Master System,
;;;; Mega Drive, BBC Micro and TI-99/4A. Three 10-bit square-wave tone
;;;; channels + one noise channel (an LFSR with white or periodic feedback),
;;;; 4-bit logarithmic attenuation (0 loudest, 15 silent, 2 dB per step).
;;;;
;;;; The noise register [PSGNOTES]: a write of the noise control leaves only
;;;; its top bit set; it shifts right once for two underflows of its counter,
;;;; the bit shifted off the end is the output, and the bit that comes in at
;;;; the top is that same bit (periodic noise) or the parity of the tapped
;;;; bits (white noise). Its length and its taps are the model's
;;;; (model/<model>.lisp): TI's chip and the one in Sega's VDPs differ there.

(in-package :dev.audio.sn76489)

(defmacro sn-model-value (key)
  "the property KEY of the build's PSG model, a constant"
  `',(model-prop (first (family-models 'sn-psg)) key))

(defconstant +sn-noise-top+ (ash 1 (- (sn-model-value :noise-bits) 1)))

(defmacro sn-white-parity (lfsr)
  "the parity of LFSR's tapped bits, in bit 0"
  `(logand (logxor ,@(mapcar (lambda (bit) `(ash ,lfsr ,(- bit)))
                             (model-prop (first (family-models 'sn-psg)) :white-taps)))
           1))

(declaim (type (simple-array u16 (4)) *sn-tone* *sn-cnt*)
         (type (simple-array u8 (4)) *sn-vol* *sn-out*)
         (type (simple-array s16 (16)) *sn-vol-tab*)
         (type u8 *sn-latch* *sn-noise-ctrl*)
         (type u16 *sn-lfsr*)
         (type u64 *sn-writes*))

(defparameter *sn-tone* (make-array 4 :element-type 'u16 :initial-element 0))
(defparameter *sn-cnt* (make-array 4 :element-type 'u16 :initial-element 0))
(defparameter *sn-vol* (make-array 4 :element-type 'u8 :initial-element 15))
(defparameter *sn-out* (make-array 4 :element-type 'u8 :initial-element 1))
;; 2 dB per step attenuation table (0 = 2048, 15 = 0)
(defparameter *sn-vol-tab*
  (make-array 16 :element-type 's16
              :initial-contents '(2048 1627 1292 1026 815 648 514 409
                                  325 258 205 163 129 103 82 0)))
(defparameter *sn-latch* 0)
(defparameter *sn-noise-ctrl* 0)
(defparameter *sn-lfsr* +sn-noise-top+)
(defparameter *sn-writes* 0)

(defun sn-reset ()
  "reset all four SN76489 channels, latch and LFSR"
  (dotimes (ch 4)
    (setf (aref *sn-tone* ch) 0 (aref *sn-cnt* ch) 0
          (aref *sn-vol* ch) 15 (aref *sn-out* ch) 1))
  (setq *sn-latch* 0 *sn-noise-ctrl* 0 *sn-lfsr* +sn-noise-top+ *sn-writes* 0)
  nil)

;; the eight registers by the latch, channel then type: tone, attenuation, ..., noise control, attenuation. Each at twice
;; its number: a tone has 10 bits and is written in two halves, which the write's mask names
(defdevice sn-reg :size #x10 :width 16 :lanes t)
(defdevreg sn-reg tone        (0 :count 3 :stride 4) :place (aref *sn-tone* i) :keep #x3FF)
(defdevreg sn-reg attenuation (2 :count 4 :stride 4) :place (aref *sn-vol* i) :keep #x0F)
;; a write of the noise control starts its shift register again
(defdevreg sn-reg noise #x0C :place *sn-noise-ctrl* :keep 7 :write ((setq *sn-lfsr* +sn-noise-top+)))
(define-device-access sn-reg)

(defun sn-write (v)
  "write byte V to the SN76489 latch/data port"
  (declare (type u8 v))
  (setq *sn-writes* (+ *sn-writes* 1))
  ;; bit 7: V names the register (bits 6..4) and has its low four bits; else V is data for the latched one
  (when (logbitp 7 v)
    (setq *sn-latch* (logand (ash v -4) 7)))
  (let* ((r *sn-latch*)
         (tone (and (= (logand r 1) 0) (< r 6)))
         (high (and tone (not (logbitp 7 v)))))
    (declare (type u8 r))
    (sn-reg-write (* 2 r)
                  (if high (ash (logand v #x3F) 4) (logand v #x0F))
                  (if high #x3F0 #x0F)))
  nil)

(defun sn-noise-period ()
  (case (logand *sn-noise-ctrl* 3)
    (0 #x10)
    (1 #x20)
    (2 #x40)
    (t (aref *sn-tone* 2))))

(defvoice sn-tone (ch 3)
  (:held (<= (aref *sn-tone* ch) 1) (aref *sn-out* ch) 1)       ; a period of 0 or 1: the output stays up, samples are played so
  (:every (aref *sn-tone* ch) :down (aref *sn-cnt* ch))
  (:toggle (aref *sn-out* ch))
  (:square (= (aref *sn-out* ch) 1) (aref *sn-vol-tab* (aref *sn-vol* ch))))

(defvoice sn-noise ()
  (:every (max 1 (sn-noise-period)) :down (aref *sn-cnt* 3))
  (:toggle (aref *sn-out* 3) :rising)
  (:shift *sn-lfsr* :right (sn-model-value :noise-bits)
          (if (logbitp 2 *sn-noise-ctrl*) (sn-white-parity *sn-lfsr*) (logand *sn-lfsr* 1)))
  (:square (= (logand *sn-lfsr* 1) 1) (aref *sn-vol-tab* (aref *sn-vol* 3))))

(defsoundchip sn76489 :divider 16 :reset (sn-reset) :step (sn-step) :out ((sn-sample)) :voices (sn-tone sn-noise))
