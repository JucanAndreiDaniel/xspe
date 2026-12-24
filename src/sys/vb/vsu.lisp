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

;; what runs by itself once a voice is started: the frequency it has now (a sweep moves it, the register stays), the
;; dividers of its clocks, and how many of these are left to the interval's end and to the envelope's next step
(declaim (type (simple-array u16 (6)) *vsu-pitch*) (type (simple-array u32 (6)) *vsu-clock*)
         (type (simple-array u8 (6)) *vsu-clock4* *vsu-clock16* *vsu-interval* *vsu-env-left*)
         (type u8 *vsu-sweep-clock* *vsu-sweep-left* *vsu-mod-at*))
(defparameter *vsu-pitch* (make-array 6 :element-type 'u16 :initial-element 0))
(defparameter *vsu-clock* (make-array 6 :element-type 'u32 :initial-element 0))
(defparameter *vsu-clock4* (make-array 6 :element-type 'u8 :initial-element 0))
(defparameter *vsu-clock16* (make-array 6 :element-type 'u8 :initial-element 0))
(defparameter *vsu-interval* (make-array 6 :element-type 'u8 :initial-element 0))
(defparameter *vsu-env-left* (make-array 6 :element-type 'u8 :initial-element 0))
(defparameter *vsu-sweep-clock* 0)
(defparameter *vsu-sweep-left* 0)
(defparameter *vsu-mod-at* 0)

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
    (setf (aref *vsu-pitch* i) 0 (aref *vsu-clock* i) 0 (aref *vsu-clock4* i) 0 (aref *vsu-clock16* i) 0
          (aref *vsu-interval* i) 0 (aref *vsu-env-left* i) 0))
  (setq *vsu-sweep* 0 *vsu-sweep-clock* 0 *vsu-sweep-left* 0 *vsu-mod-at* 0)
  (setq *vsu-lfsr* 0)
  (setq *vsu-out* 0)
  (sched-in +ev-vsu+ +vsu-sample-cycles+)
  nil)

(defun vsu-start (ch)
  "voice CH starts: its wave, its clocks and its frequency from the beginning; the envelope's level stays"
  (declare (type u32 ch))
  (setf (aref *vsu-pitch* ch) (aref *vsu-freq* ch) (aref *vsu-phase* ch) 0
        (aref *vsu-clock* ch) 0 (aref *vsu-clock4* ch) 4 (aref *vsu-clock16* ch) 4
        (aref *vsu-interval* ch) (+ (logand (aref *vsu-intl* ch) 31) 1)
        (aref *vsu-env-left* ch) (+ (logand (aref *vsu-ev0* ch) 7) 1))
  (when (= ch 4)
    (setq *vsu-sweep-clock* (if (logbitp 7 *vsu-sweep*) 8 1) *vsu-sweep-left* (logand (ash *vsu-sweep* -4) 7) *vsu-mod-at* 0))
  (when (= ch 5) (setq *vsu-lfsr* 1))
  nil)

;;; ---- The registers: bytes, all of them write-only ----
;; wave and modulation RAM take a byte at every address of a word; a channel's registers are every 40h
(defdevice vsu :size #x800 :width 8)
(defdevreg vsu wave      (#x000 :count #x280 :stride 1) :access :wo :place (aref *vsu-wave* (ash i -2)) :keep #x3F)
(defdevreg vsu mod       (#x280 :count #x180 :stride 1) :access :wo :place (aref *vsu-mod* (logand (ash i -2) #x1F)))
(defdevreg vsu intl      (#x400 :count 6 :stride #x40) :access :wo :place (aref *vsu-intl* i)
  :write ((when (logbitp 7 v) (vsu-start i))))
(defdevreg vsu lrv       (#x404 :count 6 :stride #x40) :access :wo :place (aref *vsu-lrv* i))
;; a frequency is 11 bits, in two bytes; a write moves the one that the voice has now as well
(defdevreg vsu freq-low  (#x408 :count 6 :stride #x40) :access :wo :place (ldb (byte 8 0) (aref *vsu-freq* i))
  :write ((setf (aref *vsu-freq* i) (logand (aref *vsu-freq* i) #x7FF)
                (aref *vsu-pitch* i) (dpb v (byte 8 0) (aref *vsu-pitch* i)))))
(defdevreg vsu freq-high (#x40C :count 6 :stride #x40) :access :wo :place (ldb (byte 8 8) (aref *vsu-freq* i)) :keep #x07
  :write ((setf (aref *vsu-pitch* i) (dpb (logand v 7) (byte 8 8) (aref *vsu-pitch* i)))))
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

;;; ---- The six voices ([BEETLE-VB] vsu.c:243-464) ----
(defvoice vsu-times (ch 6)              ; what moves a voice: the interval's end, the envelope, channel 4's sweep
  (:while (logbitp 7 (aref *vsu-intl* ch)))
  (:every 19200 :by +vsu-sample-cycles+ (aref *vsu-clock* ch)) ; 0.96 ms
  (:branch
   (:every 4 :down (aref *vsu-clock4* ch))                     ; 3.84 ms
   (:branch
    (:while (logbitp 5 (aref *vsu-intl* ch)))
    (:every (+ (logand (aref *vsu-intl* ch) 31) 1) :down (aref *vsu-interval* ch))
    (:set (aref *vsu-intl* ch) (logand (aref *vsu-intl* ch) #x7F)))
   (:every 4 :down (aref *vsu-clock16* ch))                    ; 15.36 ms
   (:while (logbitp 0 (aref *vsu-ev1* ch)))
   (:every (+ (logand (aref *vsu-ev0* ch) 7) 1) :down (aref *vsu-env-left* ch))
   (:while (or (logbitp 1 (aref *vsu-ev1* ch)) (/= (aref *vsu-env* ch) (if (logbitp 3 (aref *vsu-ev0* ch)) 15 0))))
   (:ramp (aref *vsu-env* ch) 0 15 :up (logand (ash (aref *vsu-ev0* ch) -3) 1) (t :again)))
  (:while (= ch 4))
  (:every (if (logbitp 7 *vsu-sweep*) 8 1) :down *vsu-sweep-clock*)
  (:while (and (/= (logand *vsu-sweep* #x70) 0) (logbitp 6 (aref *vsu-ev1* 4))))
  (:every (logand (ash *vsu-sweep* -4) 7) :down *vsu-sweep-left*)
  (:branch                              ; the register's frequency with a signed byte of the table added, one after the other
   (:while (and (logbitp 4 (aref *vsu-ev1* 4)) (or (< *vsu-mod-at* 32) (logbitp 5 (aref *vsu-ev1* 4)))))
   (:set (aref *vsu-pitch* 4) (logand (+ (aref *vsu-freq* 4) (sext 8 (aref *vsu-mod* (logand *vsu-mod-at* 31)))) #x7FF))
   (:set *vsu-mod-at* (+ (logand *vsu-mod-at* 31) 1)))
  (:while (not (logbitp 4 (aref *vsu-ev1* 4))))
  (:let (from u32 (aref *vsu-pitch* 4)) (by u32 (ash (aref *vsu-pitch* 4) (- (logand *vsu-sweep* 7)))))
  (:branch (:while (not (logbitp 3 *vsu-sweep*))) (:set (aref *vsu-pitch* 4) (- from by)))
  (:while (logbitp 3 *vsu-sweep*))
  (:branch (:while (> (+ from by) #x7FF)) (:set (aref *vsu-intl* 4) (logand (aref *vsu-intl* 4) #x7F))) ; too high: off
  (:while (<= (+ from by) #x7FF))
  (:set (aref *vsu-pitch* 4) (+ from by)))

(defmacro vsu-side (ch at)
  "voice CH's volume at the side whose four bits stand at bit AT of its level: 5 bits of the envelope times the level"
  `(let ((v (* (aref *vsu-env* ,ch) (logand (ash (aref *vsu-lrv* ,ch) (- ,at)) 15))))
     (declare (type u32 v))
     (if (= v 0) 0 (+ (ash v -3) 1))))

(defvoice vsu-wave-voice (ch 5)         ; a phase whose bits 16..20 are the place in a wave of 32
  (:while (logbitp 7 (aref *vsu-intl* ch)) :silent)
  (:add (aref *vsu-phase* ch) (floor (* #x10000 +vsu-sample-cycles+) (* 4 (- 2048 (aref *vsu-pitch* ch)))) 32 21)
  (:wave (if (< (aref *vsu-ram* ch) 5)
             (- (aref *vsu-wave* (+ (* (aref *vsu-ram* ch) 32) (logand (ash (aref *vsu-phase* ch) -16) 31))) 32)
             0)
         (vsu-side ch 4) (vsu-side ch 0) :shift 2))

(defvoice vsu-noise ()                  ; channel 5: a shift every 40 * (2048 - frequency) cycles
  (:while (logbitp 7 (aref *vsu-intl* 5)) :silent)
  (:every (* 40 (- 2048 (aref *vsu-pitch* 5))) :by +vsu-sample-cycles+ (aref *vsu-phase* 5))
  (:shift *vsu-lfsr* :left 15
          (logxor (logand (ash *vsu-lfsr* -7) 1)
                  (logand (ash *vsu-lfsr* (- (aref *vsu-taps* (logand (ash (aref *vsu-ev1* 5) -4) 7)))) 1)
                  1))
  (:wave (if (logbitp 0 *vsu-lfsr*) 31 -32) (vsu-side 5 4) (vsu-side 5 0) :shift 2))

(defvoices vsu-move (vsu-times))

;;; ---- Sample event ----
(defun vsu-sample-event ()
  (let ((suml 0) (sumr 0))
    (declare (type s32 suml sumr))
    (voices-sound (vsu-wave-voice vsu-noise) suml sumr)
    (vsu-move)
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
