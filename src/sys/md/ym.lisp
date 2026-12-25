;;;; ym.lisp - the Mega Drive's YM2612 wiring: master-clock Timers A and B, port dispatch,
;;;;           and 48 kHz stereo mixer with the SN76489 PSG (psg.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The YM2612 chip itself (registers, 6-ch 4-op FM synthesis, Channel 3 special mode,
;;;; LFO AM/PM, SSG-EG, DAC) lives in src/dev/audio/ym2612 (package :dev.audio.ym2612)
;;;; on top of src/dev/audio/fm. This file adds Mega Drive's cycle-exact master-clock
;;;; timer catch-up (1008 master clocks per FM sample) and 48 kHz stereo output.

(in-package :sys.md)

(defconstant +ym-sample-clocks+ 1008)   ; master clocks per YM2612 FM sample (144 * 7)

(declaim (type u8 *md-ym-status* *md-ym-ctl* *audio-on*)
         (type u64 *ym-a-next* *ym-b-next* *aud-master* *aud-acc* *ym-clk-acc* *psg-clk-acc*))

(defparameter *md-ym-status* 0)
(defparameter *md-ym-ctl* 0)
(defparameter *ym-a-next* 0)
(defparameter *ym-b-next* 0)
(defparameter *audio-on* 1)
(defparameter *aud-master* 0)
(defparameter *aud-acc* 0)
(defparameter *ym-clk-acc* 0)
(defparameter *psg-clk-acc* 0)

;;; ---- master-clock timers A and B -----------------------------------------------------------------

(defun ym-a-period ()
  (* (- 1024 (logior (ash (aref *ym-reg* #x24) 2) (logand (aref *ym-reg* #x25) 3))) +ym-sample-clocks+))

(defun ym-b-period ()
  (* (- 256 (aref *ym-reg* #x26)) 16 +ym-sample-clocks+))

(defun ym-catch-up ()
  "the running timers' overflows up to now: their flags (when enabled) and their next overflow"
  (when (and (logbitp 0 *md-ym-ctl*) (>= *now* *ym-a-next*))
    (let ((p (ym-a-period)))
      (declare (type u64 p))
      (setq *ym-a-next* (+ *ym-a-next* (* p (+ (floor (- *now* *ym-a-next*) p) 1))))
      (when (logbitp 2 *md-ym-ctl*) (setq *md-ym-status* (logior *md-ym-status* 1)))))
  (when (and (logbitp 1 *md-ym-ctl*) (>= *now* *ym-b-next*))
    (let ((p (ym-b-period)))
      (declare (type u64 p))
      (setq *ym-b-next* (+ *ym-b-next* (* p (+ (floor (- *now* *ym-b-next*) p) 1))))
      (when (logbitp 3 *md-ym-ctl*) (setq *md-ym-status* (logior *md-ym-status* 2)))))
  nil)

(defun ym-ctl-write (v)
  "register 27h: master-clock timers A/B control"
  (declare (type u8 v))
  (ym-catch-up)
  (when (and (logbitp 0 v) (not (logbitp 0 *md-ym-ctl*))) (setq *ym-a-next* (+ *now* (ym-a-period))))
  (when (and (logbitp 1 v) (not (logbitp 1 *md-ym-ctl*))) (setq *ym-b-next* (+ *now* (ym-b-period))))
  (when (logbitp 4 v) (setq *md-ym-status* (logand *md-ym-status* 2)))
  (when (logbitp 5 v) (setq *md-ym-status* (logand *md-ym-status* 1)))
  (setq *md-ym-ctl* (logand v #xCF))
  nil)

;;; ---- 48 kHz stereo mixer (YM2612 + SN76489 PSG) --------------------------------------------------

(defun ym-step-sample () (ym2612-step))
(defun ym-keycode (fnum blk) (declare (type u16 fnum) (type u8 blk)) (fm-keycode fnum blk))
(defun ym-phase-inc (ch op) (declare (type u8 ch op)) (ym2612-phase-inc ch op))
(defun ym-lfo-am () (ym2612-lfo-am))
(defun ym-lfo-pm-delta (fnum fms) (declare (type u16 fnum) (type u8 fms)) (ym2612-lfo-pm-delta fnum fms))

(defun audio-catch-up ()
  "advance YM2612 and PSG to *NOW* and emit 48 kHz stereo samples when *AUDIO-ON* is 1"
  (when (> *now* *aud-master*)
    (let ((rem (- *now* *aud-master*)))
      (declare (type u64 rem))
      (setq *aud-master* *now*)
      (when (= *audio-on* 1)
        (let ((hz (if (= *pal* 1) 53203424 53693175)))
          (declare (type u64 hz))
          (loop while (> rem 0) do
            (let* ((need (floor (+ (- hz *aud-acc*) 47999) 48000))
                   (step (if (< rem need) rem need)))
              (declare (type u64 need step))
              (setq rem (- rem step)
                    *ym-clk-acc* (+ *ym-clk-acc* step)
                    *psg-clk-acc* (+ *psg-clk-acc* step)
                    *aud-acc* (+ *aud-acc* (* step 48000)))
              (loop while (>= *ym-clk-acc* +ym-sample-clocks+) do
                (setq *ym-clk-acc* (- *ym-clk-acc* +ym-sample-clocks+))
                (ym2612-step))
              (loop while (>= *psg-clk-acc* +psg-clocks+) do
                (setq *psg-clk-acc* (- *psg-clk-acc* +psg-clocks+))
                (sn-step))
              (when (>= *aud-acc* hz)
                (setq *aud-acc* (- *aud-acc* hz))
                (let* ((psg (ash (sn-sample) -1))
                       (l (/ (float (max -32767 (min 32767 (+ *ym-out-l* psg))) 1.0) 32768.0))
                       (r (/ (float (max -32767 (min 32767 (+ *ym-out-r* psg))) 1.0) 32768.0)))
                  (declare (type s32 psg))
                  (audio-put l r)))))))))
  nil)

;;; ---- YM2612 ports & power-on ---------------------------------------------------------------------

(defun ym-read (a)
  "a read of port A (0-3): the status"
  (declare (type u32 a) (ignore a))
  (ym-catch-up)
  *md-ym-status*)

(defun ym-write (a v)
  "port A (0-3) written with V: 0 and 2 an address of part I and II, 1 and 3 a data write"
  (declare (type u32 a) (type u8 v))
  (audio-catch-up)
  (when (and (= (logand a 3) 1) (= (logand *ym-addr* #xFF) #x27))
    (ym-ctl-write v))
  (ym2612-write a v)
  nil)

(defun ym-power-on ()
  (ym2612-reset)
  (setq *md-ym-status* 0 *md-ym-ctl* 0 *ym-a-next* 0 *ym-b-next* 0
        *aud-master* 0 *aud-acc* 0 *ym-clk-acc* 0 *psg-clk-acc* 0)
  nil)
