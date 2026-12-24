;;;; vsu.lisp - the VSU: 6-channel wavetable + noise audio synthesizer (core:audio out).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :sys.vb)

;;; ---- State arrays ----
(declaim (type (simple-array u8 (160)) *vsu-wave*))
(defparameter *vsu-wave* (make-array 160 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u8 (32)) *vsu-mod*))
(defparameter *vsu-mod* (make-array 32 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u8 (6)) *vsu-intl*))
(defparameter *vsu-intl* (make-array 6 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u8 (6)) *vsu-lrv*))
(defparameter *vsu-lrv* (make-array 6 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u16 (6)) *vsu-freq*))
(defparameter *vsu-freq* (make-array 6 :element-type 'u16 :initial-element 0))

(declaim (type (simple-array u16 (6)) *vsu-ev0*))
(defparameter *vsu-ev0* (make-array 6 :element-type 'u16 :initial-element 0))

(declaim (type (simple-array u16 (6)) *vsu-ev1*))
(defparameter *vsu-ev1* (make-array 6 :element-type 'u16 :initial-element 0))

(declaim (type (simple-array u8 (6)) *vsu-ram*))
(defparameter *vsu-ram* (make-array 6 :element-type 'u8 :initial-element 0))

(declaim (type u8 *vsu-sweep*))
(defparameter *vsu-sweep* 0)

(declaim (type (simple-array u32 (6)) *vsu-phase*))
(defparameter *vsu-phase* (make-array 6 :element-type 'u32 :initial-element 0))

(declaim (type (simple-array u8 (6)) *vsu-env*))
(defparameter *vsu-env* (make-array 6 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u16 (6)) *vsu-env-tick*))
(defparameter *vsu-env-tick* (make-array 6 :element-type 'u16 :initial-element 0))

;; the noise: 0 at power-on, 1 when its voice starts or its tap is written ([BEETLE-VB] vsu.c:127, 187, 233)
(declaim (type u32 *vsu-lfsr*))
(defparameter *vsu-lfsr* 0)

(declaim (type (simple-array u8 (8)) *vsu-taps*))
(defparameter *vsu-taps* (make-array 8 :element-type 'u8 :initial-contents '(14 10 13 4 8 6 9 11)))

(defvar *vsu-rs* (make-aud-rs))
(declaim (type u8 *vsu-out*))
(defparameter *vsu-out* 0)

;;; ---- Reset ----
(defun vsu-reset ()
  (dotimes (i 160) (setf (aref *vsu-wave* i) 0))
  (dotimes (i 32)  (setf (aref *vsu-mod* i) 0))
  (dotimes (i 6)
    (setf (aref *vsu-intl* i) 0)
    (setf (aref *vsu-lrv* i) 0)
    (setf (aref *vsu-freq* i) 0)
    (setf (aref *vsu-ev0* i) 0)
    (setf (aref *vsu-ev1* i) 0)
    (setf (aref *vsu-ram* i) 0)
    (setf (aref *vsu-phase* i) 0)
    (setf (aref *vsu-env* i) 0)
    (setf (aref *vsu-env-tick* i) 0))
  (setq *vsu-sweep* 0)
  (setq *vsu-lfsr* 0)
  (setq *vsu-out* 0)
  (sched-in +ev-vsu+ +vsu-sample-cycles+)
  nil)

;;; ---- The registers: bytes, all of them write-only ----
;; wave and modulation RAM take a byte at every address of a word; a channel's registers are every 40h
(defdevice vsu :size #x800 :width 8)
(defdevreg vsu wave      (#x000 :count #x280 :stride 1) :access :wo :place (aref *vsu-wave* (ash i -2)) :keep #x3F)
(defdevreg vsu mod       (#x280 :count #x180 :stride 1) :access :wo :place (aref *vsu-mod* (logand (ash i -2) #x1F)))
(defdevreg vsu intl      (#x400 :count 6 :stride #x40) :access :wo :place (aref *vsu-intl* i)
  :write ((when (and (= i 5) (logbitp 7 v)) (setq *vsu-lfsr* 1) (setf (aref *vsu-phase* 5) 0))))
(defdevreg vsu lrv       (#x404 :count 6 :stride #x40) :access :wo :place (aref *vsu-lrv* i))
;; a frequency is 11 bits, in two bytes
(defdevreg vsu freq-low  (#x408 :count 6 :stride #x40) :access :wo :place (ldb (byte 8 0) (aref *vsu-freq* i))
  :write ((setf (aref *vsu-freq* i) (logand (aref *vsu-freq* i) #x7FF))))
(defdevreg vsu freq-high (#x40C :count 6 :stride #x40) :access :wo :place (ldb (byte 8 8) (aref *vsu-freq* i)) :keep #x07)
(defdevreg vsu ev0       (#x410 :count 6 :stride #x40) :access :wo :place (aref *vsu-ev0* i)
  :write ((setf (aref *vsu-env* i) (ash v -4))))
(defdevreg vsu ev1       (#x414 :count 6 :stride #x40) :access :wo :place (aref *vsu-ev1* i) :keep #x73
  :write ((when (= i 5) (setq *vsu-lfsr* 1))))
(defdevreg vsu ram       (#x418 :count 6 :stride #x40) :access :wo :place (aref *vsu-ram* i) :keep #x0F)
;; channel 5 alone has the sweep and modulation control
(defdevreg vsu sweep     #x51C :access :wo :place *vsu-sweep*)
(defdevreg vsu stop      #x580 :access :wo
  :fields ((all 0 1 :act ((dotimes (ch 6)
                            (setf (aref *vsu-intl* ch) (logandc2 (aref *vsu-intl* ch) #x80)))))))
(define-device-access vsu :write vsu-write8)

;;; ---- The six voices ----
(defvoice vsu-wave-voice (ch 5)         ; a phase whose bits 16..20 are the place in a wave of 32
  (:while (logbitp 7 (aref *vsu-intl* ch)) :silent)
  (:let (period u32 (max 1 (- 2048 (aref *vsu-freq* ch)))))
  (:add (aref *vsu-phase* ch) (floor (* #x10000 +vsu-sample-cycles+) (* 4 period)) 32 21)
  (:wave (if (< (aref *vsu-ram* ch) 5)
             (- (aref *vsu-wave* (+ (* (aref *vsu-ram* ch) 32) (logand (ash (aref *vsu-phase* ch) -16) 31))) 32)
             0)
         (* (ash (aref *vsu-lrv* ch) -4) (aref *vsu-env* ch))
         (* (logand (aref *vsu-lrv* ch) #xF) (aref *vsu-env* ch))
         :shift -1))

(defvoice vsu-noise ()                  ; channel 5: a shift every 40 * (2048 - frequency) cycles ([BEETLE-VB] vsu.c:343)
  (:while (logbitp 7 (aref *vsu-intl* 5)) :silent)
  (:every (* 40 (- 2048 (aref *vsu-freq* 5))) :by +vsu-sample-cycles+ (aref *vsu-phase* 5))
  (:shift *vsu-lfsr* :left 15
          (logxor (logand (ash *vsu-lfsr* -7) 1)
                  (logand (ash *vsu-lfsr* (- (aref *vsu-taps* (logand (ash (aref *vsu-ev1* 5) -4) 7)))) 1)
                  1))
  (:wave (if (logbitp 0 *vsu-lfsr*) 31 -32)
         (* (ash (aref *vsu-lrv* 5) -4) (aref *vsu-env* 5))
         (* (logand (aref *vsu-lrv* 5) #xF) (aref *vsu-env* 5))
         :shift -1))

;;; ---- Sample event ----
(defun vsu-sample-event ()
  (let ((suml 0) (sumr 0))
    (declare (type s32 suml sumr))
    (voices-sound (vsu-wave-voice vsu-noise) suml sumr)
    (let ((l (aud-sat16 suml))
          (r (aud-sat16 sumr)))
      (declare (type s32 l r))
      (setq *vsu-last-l* l
            *vsu-last-r* r
            *vsu-samples* (+ *vsu-samples* 1))
      (when (= *vsu-out* 0)
        (setq *vsu-out*
              (if (and (= *audio-on* 1) (= (aout-start 44100) 1)) 1 2))
        (when (= *vsu-out* 1)
          (aud-rs-set *vsu-rs* 44100 (aout-rate) (aout-rule 0))))
      (when (= *vsu-out* 1)
        (aud-rs-feed (*vsu-rs* l r ol or)
          (aout-frame ol or))))
    (sched-in +ev-vsu+ +vsu-sample-cycles+))
  nil)
