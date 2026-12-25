;;;; facts.lisp - what VOICE-FACTS reads off a voice's lines against what the chip does with the same registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A line says for one setting of the registers: the waves (of a noise: the shifts) in a number of the chip's steps, as
;;;; :num, :den and :clock give them and as counted at the chip's own state; and the highest and the lowest level, which are
;;;; :amp and its negative, or 0. The counted numbers do not come from the lines' reader, so a line read wrongly is seen.

(defpackage :voice-facts-test (:use :cl :core))
(in-package :voice-facts-test)

(defparameter *wrong* 0)

(defun report (what said counted low high amp)
  (let ((ok (and (<= (abs (- said counted)) 1) (or (null amp) (and (= high amp) (or (= low (- amp)) (= low 0)))))))
    (unless ok (setq *wrong* (+ *wrong* 1)))
    (format t "~A: ~D said, ~D counted" what said counted)
    (when amp (format t "; amplitude ~D said, level ~D to ~D" amp low high))
    (format t "~A~%" (if ok "" "  WRONG"))))

(defmacro facts-hold (what (voice &optional (index 0)) waves step end &optional level)
  "some WAVES of VOICE number INDEX: STEP is the chip's; END is true at a step that ends a wave, WAS the watched value before it"
  (let ((facts (voice-facts voice)))
    `(let* ((,(or (first (getf facts :index)) 'only) ,index)
            (den (* ,(getf facts :den) (cond ,@(getf facts :clock))))
            (num ,(getf facts :num))
            (steps (truncate (* den ,waves) num))
            (n 0) (high -999999) (low 999999) (was 0))
       (dotimes (i (+ 1 (truncate (* 2 den) num))) ,step)
       (setq was ,(first end))
       (dotimes (i steps)
         ,step
         (let ((now ,(first end)))
           (when ,(second end) (setq n (+ n 1)))
           (setq was now)
           ,@(when level `((setq high (max high ,level) low (min low ,level))))))
       (report ,what (truncate (* steps num) den) n low high ,(if level (first (getf facts :amp)) nil)))))

(defmacro kind-now (voice &optional (index 0))
  (let ((facts (voice-facts voice)))
    `(let ((,(or (first (getf facts :index)) 'only) ,index))
       (cond ,@(getf facts :kinds)))))

;;; ---- the SN76489: a tone at periods of both ends, the noise at two of its own periods and on the third tone's
(dev.audio.sn76489::sn-reset)
(dolist (p '(2 3 100 1023))
  (dotimes (n 3)
    (setf (aref dev.audio.sn76489::*sn-tone* n) p (aref dev.audio.sn76489::*sn-vol* n) (if (= n 1) 3 15)))
  (facts-hold (list 'sn-tone p) (dev.audio.sn76489::sn-tone 1) 40 (dev.audio.sn76489::sn-step)
              ((aref dev.audio.sn76489::*sn-out* 1) (< now was)) (voices-level (dev.audio.sn76489::sn-tone))))
(setf (aref dev.audio.sn76489::*sn-vol* 3) 5 (aref dev.audio.sn76489::*sn-tone* 2) 77)
(dolist (c '(4 6 7))
  (setq dev.audio.sn76489::*sn-noise-ctrl* c)
  (facts-hold (list 'sn-noise c) (dev.audio.sn76489::sn-noise) 50 (dev.audio.sn76489::sn-step)
              (dev.audio.sn76489::*sn-lfsr* (/= now was)) (voices-level (dev.audio.sn76489::sn-noise))))

;;; ---- the AY-3-8910: a tone alone, the noise's shifts, the saw of the envelope
(defun ay (reg v) (dev.audio.ay8910::ay-write-addr reg) (dev.audio.ay8910::ay-write-data v))
(dev.audio.ay8910::ay-reset)
(ay 7 #x38)
(ay 10 11)
(dolist (p '(1 2 300 4095))
  (ay 4 (logand p 255))
  (ay 5 (ash p -8))
  (facts-hold (list 'ay-tone p) (dev.audio.ay8910::ay-tone 2) 20 (dev.audio.ay8910::ay-step)
              ((aref dev.audio.ay8910::*ay-out* 2) (< now was)) (voices-level (dev.audio.ay8910::ay-tone))))
(dolist (p '(0 1 31))
  (ay 6 p)
  (facts-hold (list 'ay-noise p) (dev.audio.ay8910::ay-noise) 60 (dev.audio.ay8910::ay-step)
              (dev.audio.ay8910::*ay-noise-lfsr* (/= now was))))
(dolist (p '(1 9 260))
  (ay 11 (logand p 255))
  (ay 12 (ash p -8))
  (ay 13 12)
  (facts-hold (list 'ay-envelope p) (dev.audio.ay8910::ay-envelope) 6 (dev.audio.ay8910::ay-step)
              (dev.audio.ay8910::*ay-env-step* (< now was))))

;;; ---- the TIA: AUDC 4, whose register changes at each shift
(dev.audio.tiasound::tiasound-reset)
(setf (aref dev.audio.tiasound::*tia-audc* 1) 4 (aref dev.audio.tiasound::*tia-audv* 1) 9)
(dolist (f '(0 1 31))
  (setf (aref dev.audio.tiasound::*tia-audf* 1) f)
  (facts-hold (list 'tia-channel f) (dev.audio.tiasound::tia-channel 1) 40 (dev.audio.tiasound::tiasound-step)
              ((aref dev.audio.tiasound::*tia-pulse* 1) (/= now was)) (voices-level (dev.audio.tiasound::tia-channel))))

;;; ---- the POKEY: 64 kHz, 15 kHz and the machine's clock; a channel on the one before it (:clock says (ENDED 1)) is not here
(dev.audio.pokey::pokey-reset)
(setq dev.audio.pokey::*pokey-skctl* 3)
(dolist (c '(0 1 #x40))
  (dolist (f '(0 40 255))
    (setq dev.audio.pokey::*pokey-audctl* c)
    (setf (aref dev.audio.pokey::*pokey-audf* 0) f (aref dev.audio.pokey::*pokey-audc* 0) #xA6)
    (facts-hold (list 'pokey-channel c f (kind-now dev.audio.pokey::pokey-channel 0)) (dev.audio.pokey::pokey-channel 0) 5
                (dev.audio.pokey::pokey-step-cycles 1) ((aref dev.audio.pokey::*pokey-out* 0) (< now was))
                (voices-level (dev.audio.pokey::pokey-channel)))))
(dolist (c '(#xA0 #x20 #xC0 #x80))
  (setf (aref dev.audio.pokey::*pokey-audc* 0) c)
  (format t "AUDC ~D: ~A~%" c (kind-now dev.audio.pokey::pokey-channel 0)))

;;; ---- the Namco WSG: a wave is the phase's way round; its samples are not all of the amplitude, so no level here
(dev.audio.namcowsg::wsg-reset)
(dolist (f '(1000 65536 #x3FFFF))
  (setf (aref dev.audio.namcowsg::*wsg-freq* 1) f (aref dev.audio.namcowsg::*wsg-vol* 1) 7)
  (facts-hold (list 'wsg-voice f) (dev.audio.namcowsg::wsg-voice 1) 20 (dev.audio.namcowsg::wsg-step)
              ((aref dev.audio.namcowsg::*wsg-phase* 1) (< now was))))

;;; ---- the YM2151: the line names a call, and its operators' clauses give each one's pitch, level and envelope
(defmacro operator-now (chip channel slot)
  "of an operator of CHIP: what a step adds to its phase, its total level, its rates and what the note adds to them"
  (let ((set (first (getf (voice-facts chip) :call))))
    `(let* ((,(first (dev.audio.fm:fm-facts set :index)) ,channel)
            (,(third (dev.audio.fm:fm-facts set :index)) ,slot)
            (op (+ (* ,channel 4) ,slot)))
       (list (aref ,(second (dev.audio.fm:fm-facts set :phase)) op) ,(first (dev.audio.fm:fm-facts set :level))
             ,@(subseq (dev.audio.fm:fm-facts set :envelope) 2 8)))))

(defun opm (reg v) (dev.audio.ym2151::ym2151-write-addr reg) (dev.audio.ym2151::ym2151-write-data v))
(dev.audio.ym2151::ym2151-reset)
(opm #x22 #xC7)                         ; channel 2: all four operators heard, on both sides
(dolist (r '(#x62 #x6A #x72)) (opm r 127))
(dolist (s '((#x4A 1 5) (#x5D 3 40) (#x50 15 12)))
  (opm #x2A (first s))                  ; the note, the multiple and the level of its last operator
  (opm #x5A (second s))
  (opm #x7A (third s))
  (opm #x9A 31)
  (opm #xBA 0)
  (opm #xDA 0)
  (opm #xFA #x5B)
  (opm #x08 #x02)
  (opm #x08 #x42)
  (let ((n 0) (was 0) (high 0) (low 0) (said (operator-now dev.audio.ym2151::opm-channel 2 3)))
    (dotimes (i 6) (dev.audio.ym2151::ym2151-step))
    (dotimes (i 4000)
      (dev.audio.ym2151::ym2151-step)
      (let ((now (dev.audio.ym2151::ym2151-sample-l)))
        (when (and (< now 0) (>= was 0)) (setq n (+ n 1)))
        (setq was now high (max high now) low (min low now))))
    (format t "rates ~A: " (rest (rest said)))
    (report (cons 'opm-operator s) (ash (* 4000 (first said)) -20) n low high
            (dev.audio.fm:fm-sin-eval 63 (* 8 (second said)) 1024))))

;;; ---- the SID: :and waves and gated :sends on sid-wave (including 3OFF on direct alone)
(defmacro sid-send-gates (index)
  (let* ((facts (voice-facts 'dev.audio.sid::sid-wave))
         (sends (getf facts :sends)))
    `(let ((,(first (getf facts :index)) ,index))
       (list ,@(mapcar (lambda (s) `(list ',(first s) (and ,@(third s)))) sends)))))

(dev.audio.sid::sid-reset)
(dolist (ctrl '(#x10 #x20 #x40 #x80))
  (dev.audio.sid::sid-write #x12 ctrl)
  (format t "SID CTRL ~X: ~A~%" ctrl (kind-now dev.audio.sid::sid-wave 2)))
(dolist (cfg '((#x00 #x1F) (#x00 #x9F) (#x04 #x9F)))
  (dev.audio.sid::sid-write #x17 (first cfg))
  (dev.audio.sid::sid-write #x18 (second cfg))
  (format t "SID ROUTE ~X MODE ~X: ~A~%" (first cfg) (second cfg) (sid-send-gates 2)))
(let ((facts (voice-facts 'dev.audio.sid::sid-wave)))
  (unless (and (null (getf facts :gates)) (null (getf facts :hidden)))
    (setq *wrong* (+ *wrong* 1))
    (format t "SID-WAVE unexpected gates ~S hidden ~S  WRONG~%" (getf facts :gates) (getf facts :hidden))))

;;; ---- a counter that goes through 0, which none of these chips has
(defparameter *toy-last* 0)
(defparameter *toy-cnt* 0)
(defparameter *toy-out* 0)
(defvoice toy ()
  (:every *toy-last* :through *toy-cnt*)
  (:toggle *toy-out*)
  (:on-off (= *toy-out* 1) 12))
(defvoices toy-step (toy))
(dolist (l '(0 1 6))
  (setq *toy-last* l)
  (facts-hold (list 'toy l) (toy) 10 (toy-step) (*toy-out* (< now was)) (voices-level (toy))))

;;; ---- what the lines do not say, for each voice of these chips
(dolist (v (reverse core::*sound-voices*))
  (let ((hidden (getf (voice-facts (first v)) :hidden)))
    (format t "~A hides ~A~%" (symbol-name (first v)) (or hidden "nothing"))))
(format t "~D wrong~%" *wrong*)
