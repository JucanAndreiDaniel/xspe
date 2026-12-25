;;;; ym2151.lisp - Yamaha YM2151 (OPM) 8-channel 4-operator stereo FM synthesizer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared FM sound chip used by CPS-1, System 16/18/24/32, Konami/Namco/Atari
;;;; arcade boards and Sharp X68000. Reuses shared FM tables, ADSR, algorithms
;;;; and Timer A/B from src/dev/audio/fm.
;;;;
;;;; Registers (00h..FFh):
;;;;   01h      LFO reset (bit 1)
;;;;   08h      Key On/Off (bits 2..0 = channel, bits 6..3 = M1/C1/M2/C2 slots)
;;;;   0Fh      Noise control (bit 7 = enable on Ch7 C2, bits 4..0 = freq)
;;;;   10h/11h  Timer A 10-bit load value (10h = bits 9..2, 11h = bits 1..0)
;;;;   12h      Timer B 8-bit load value (ticks every 16 FM samples)
;;;;   14h      Timer control (0=LoadA, 1=LoadB, 2=IrqEnA, 3=IrqEnB, 4=RstA, 5=RstB, 7=CSM)
;;;;   18h/19h  LFO frequency / PMD (bit 7=1) & AMD (bit 7=0)
;;;;   1Bh      CT1/CT2 output pins (bits 7..6) and LFO waveform (bits 1..0)
;;;;   20h..27h RL pan (7=R, 6=L), Feedback (5..3), Connection/Algorithm (2..0)
;;;;   28h..2Fh Key Code (6..4 = octave, 3..0 = note)
;;;;   30h..37h Key Fraction (7..2 = 6-bit fraction)
;;;;   38h..3Fh PMS (6..4), AMS (1..0)
;;;;   40h..FFh 32 operators (4 slots x 8 ch): DT1/MUL, TL, KS/AR, AMS-EN/D1R, DT2/D2R, D1L/RR

(in-package :dev.audio.ym2151)

(declaim (type (simple-array u8 (256)) *opm-regs*)
         (type (simple-array u32 (32)) *opm-phase* *opm-pinc*)
         (type (simple-array u16 (32)) *opm-eg*)
         (type (simple-array u8 (32)) *opm-eg-state*)
         (type (simple-array s16 (8)) *opm-fb0* *opm-fb1*)
         (type (simple-array u32 (16)) *opm-note-inc*)
         (type fm-timers *opm-timers*)
         (type u8 *opm-addr* *opm-status* *opm-ct* *opm-eg-div*
               *opm-noise-cnt* *opm-noise-out* *opm-pmd* *opm-amd*)
         (type u16 *opm-eg-cnt*)
         (type u32 *opm-noise-lfsr*)
         (type s32 *opm-out-l* *opm-out-r*)
         (type u64 *opm-writes*))

;; Base phase increments (20-bit accumulator, ~55930 Hz FM sample rate at 3.579545 MHz)
;; Indexed by OPM 4-bit note code at Octave 4 (A4 = 440 Hz -> inc ~ 8248; shifted by octave - 4)
(defparameter *opm-note-inc*
  (make-array 16 :element-type 'u32
              :initial-contents
              '(5196 5505 5832 5832 6179 6547 6936 6936
                7348 7785 8248 8248 8739 9258 9809 9809)))

(defparameter *opm-regs* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *opm-phase* (make-array 32 :element-type 'u32 :initial-element 0))
(defparameter *opm-pinc* (make-array 32 :element-type 'u32 :initial-element 0))
(defparameter *opm-eg* (make-array 32 :element-type 'u16 :initial-element 1023))
(defparameter *opm-eg-state* (make-array 32 :element-type 'u8 :initial-element 0))
(defparameter *opm-fb0* (make-array 8 :element-type 's16 :initial-element 0))
(defparameter *opm-fb1* (make-array 8 :element-type 's16 :initial-element 0))
(defparameter *opm-timers* (make-fm-timers))

(defparameter *opm-addr* 0)
(defparameter *opm-status* 0)
(defparameter *opm-ct* 0)
(defparameter *opm-eg-div* 0)
(defparameter *opm-eg-cnt* 0)                     ; the clocks of the envelopes
(defparameter *opm-noise-cnt* 0)
(defparameter *opm-noise-out* 1)
(defparameter *opm-noise-lfsr* 1)
(defparameter *opm-pmd* 0)
(defparameter *opm-amd* 0)
(defparameter *opm-out-l* 0)
(defparameter *opm-out-r* 0)
(defparameter *opm-writes* 0)

(defun ym2151-reset ()
  "reset all YM2151 registers, timers, operators and stereo output"
  (dotimes (i 256) (setf (aref *opm-regs* i) 0))
  (dotimes (i 32)
    (setf (aref *opm-phase* i) 0
          (aref *opm-pinc* i) 0
          (aref *opm-eg* i) 1023
          (aref *opm-eg-state* i) 0))
  (dotimes (ch 8)
    (setf (aref *opm-fb0* ch) 0 (aref *opm-fb1* ch) 0))
  (fm-timers-reset *opm-timers*)
  (setq *opm-addr* 0 *opm-status* 0 *opm-ct* 0 *opm-eg-div* 0 *opm-eg-cnt* 0
        *opm-noise-cnt* 0 *opm-noise-out* 1 *opm-noise-lfsr* 1
        *opm-pmd* 0 *opm-amd* 0 *opm-out-l* 0 *opm-out-r* 0 *opm-writes* 0)
  nil)

(defun opm-update-ch-freq (ch)
  "recompute phase increments for all 4 operators of channel CH from KC, KF, MUL and DT2"
  (declare (type u8 ch))
  (let* ((kc (aref *opm-regs* (+ #x28 ch)))
         (kf (ash (aref *opm-regs* (+ #x30 ch)) -2))
         (oct (logand (ash kc -4) 7))
         (note (logand kc #x0F))
         (base (aref *opm-note-inc* note))
         (f0 (+ base (ash (* base kf) -10)))
         (scaled (if (>= oct 4)
                     (ash f0 (- oct 4))
                     (let ((rsh (- 4 oct)))
                       (declare (type u8 rsh))
                       (ash f0 (- rsh))))))
    (declare (type u8 kc kf oct note) (type u32 base f0 scaled))
    (dotimes (slot 4)
      (let* ((op (+ (* ch 4) slot))
             (rgrp (fm-reg-slot slot))
             (r40 (aref *opm-regs* (+ #x40 (* rgrp 8) ch)))
             (rC0 (aref *opm-regs* (+ #xC0 (* rgrp 8) ch)))
             (mul (logand r40 #x0F))
             (dt2 (logand (ash rC0 -6) 3))
             (dt2-mul (case dt2 (0 256) (1 319) (2 342) (t 364)))
             (fdt (ash (* scaled dt2-mul) -8)))
        (declare (type u8 op rgrp r40 rC0 mul dt2) (type u32 dt2-mul fdt))
        (setf (aref *opm-pinc* op) (fm-mul-inc fdt mul)))))
  nil)

(defun ym2151-write-addr (v)
  "latch YM2151 register index (00h..FFh)"
  (declare (type u8 v))
  (setq *opm-addr* v)
  nil)

(defdevice opm-reg :size #x100 :width 8 :rest-write ((setf (aref *opm-regs* off) v)))
(defdevreg opm-reg test          #x01 :place (aref *opm-regs* #x01))
(defdevreg opm-reg key-on        #x08 :place (aref *opm-regs* #x08)
  :write ((opm-fm-key (logand v 7) (logand (ash v -3) 15))))
(defdevreg opm-reg noise         #x0F :place (aref *opm-regs* #x0F))
(defdevreg opm-reg timer-a-high  #x10 :place (aref *opm-regs* #x10) :write ((fm-timers-write-ta-hi *opm-timers* v)))
(defdevreg opm-reg timer-a-low   #x11 :place (aref *opm-regs* #x11) :write ((fm-timers-write-ta-lo *opm-timers* v)))
(defdevreg opm-reg timer-b       #x12 :place (aref *opm-regs* #x12) :write ((fm-timers-write-tb *opm-timers* v)))
(defdevreg opm-reg timer-control #x14 :place (aref *opm-regs* #x14)
  :write ((setq *opm-status* (fm-timers-write-ctrl *opm-timers* v))))
(defdevreg opm-reg lfo-frequency #x18 :place (aref *opm-regs* #x18))
;; bit 7 says which of the two depths the other bits are
(defdevreg opm-reg lfo-depth     #x19 :place (aref *opm-regs* #x19)
  :write ((if (logbitp 7 v) (setq *opm-pmd* (logand v #x7F)) (setq *opm-amd* (logand v #x7F)))))
(defdevreg opm-reg outputs-wave  #x1B :place (aref *opm-regs* #x1B) :write ((setq *opm-ct* (logand (ash v -6) 3))))
;; per channel
(defdevreg opm-reg pan-feedback  (#x20 :count 8) :place (aref *opm-regs* (+ #x20 i)))
(defdevreg opm-reg key-code      (#x28 :count 8) :place (aref *opm-regs* (+ #x28 i)) :write ((opm-update-ch-freq i)))
(defdevreg opm-reg key-fraction  (#x30 :count 8) :place (aref *opm-regs* (+ #x30 i)) :write ((opm-update-ch-freq i)))
(defdevreg opm-reg pm-am-sens    (#x38 :count 8) :place (aref *opm-regs* (+ #x38 i)))
;; per operator: the index is 8 slot + channel
(defdevreg opm-reg detune-mul    (#x40 :count 32) :place (aref *opm-regs* (+ #x40 i))
  :write ((opm-update-ch-freq (logand i 7))))
(defdevreg opm-reg total-level   (#x60 :count 32) :place (aref *opm-regs* (+ #x60 i)))
(defdevreg opm-reg scale-attack  (#x80 :count 32) :place (aref *opm-regs* (+ #x80 i)))
(defdevreg opm-reg am-decay1     (#xA0 :count 32) :place (aref *opm-regs* (+ #xA0 i)))
(defdevreg opm-reg detune2-decay2 (#xC0 :count 32) :place (aref *opm-regs* (+ #xC0 i))
  :write ((opm-update-ch-freq (logand i 7))))
(defdevreg opm-reg level1-release (#xE0 :count 32) :place (aref *opm-regs* (+ #xE0 i)))
(define-device-access opm-reg)

(defun ym2151-write-data (v)
  "write V into currently latched YM2151 register"
  (declare (type u8 v))
  (setq *opm-writes* (+ *opm-writes* 1))
  (opm-reg-write *opm-addr* v)
  nil)

(defun ym2151-read-status ()
  "read YM2151 status register (bit 0 = Timer A flag, bit 1 = Timer B flag)"
  (logand *opm-status* #x03))

(defun ym2151-irq-p ()
  "1 when an enabled YM2151 Timer A or Timer B overflow flag is pending"
  (fm-timers-irq-p *opm-timers*))

(defun ym2151-ct-pins ()
  "2-bit CT2:CT1 output pins from register 1Bh bits 7..6"
  *opm-ct*)

(defmacro opm-op (base)
  "the register from BASE on for channel CH, operator SLOT"
  `(aref *opm-regs* (+ ,base (* (fm-reg-slot slot) 8) ch)))

(defun opm-scale (ch slot)
  "what the note of channel CH adds to twice the rates of operator SLOT: the upper 5 bits of its key code, shifted by KS
(80h, bits 7-6; [MAME] 3rdparty/ymfm/src/ymfm_opm.cpp:273, 299)"
  (declare (type u8 ch slot))
  (ash (logand (ash (aref *opm-regs* (+ #x28 ch)) -2) #x1F) (- (ash (opm-op #x80) -6) 3)))

(deffm opm-fm (ch 8 slot 4)
  (:algorithm (logand (aref *opm-regs* (+ #x20 ch)) 7))
  (:feedback (logand (ash (aref *opm-regs* (+ #x20 ch)) -3) 7) 9 *opm-fb0* *opm-fb1*)
  (:phase *opm-phase* *opm-pinc* -2)
  (:level (logand (opm-op #x60) #x7F) *opm-eg* 1000)
  (:envelope *opm-eg-state* fm-step-op-eg
             (logand (opm-op #x80) #x1F) (logand (opm-op #xA0) #x1F) (logand (opm-op #xC0) #x1F)
             (logand (ash (opm-op #xE0) -4) #x0F) (logand (opm-op #xE0) #x0F)
             (opm-scale ch slot) *opm-eg-cnt*))

(defvoice opm-clocks ()                 ; the timers each step, the envelopes every third
  (:do (setq *opm-status* (fm-timers-step *opm-timers*)))
  (:every 3 :up *opm-eg-div*)
  (:set *opm-eg-cnt* (logand (+ *opm-eg-cnt* 1) #xFFFF))
  (:do (opm-fm-envelopes)))

(defvoice opm-noise ()
  (:every (- 32 (logand (aref *opm-regs* #x0F) #x1F)) :up *opm-noise-cnt*)
  (:shift *opm-noise-lfsr* :right 17 (logand (logxor *opm-noise-lfsr* (ash *opm-noise-lfsr* -3)) 1))
  (:set *opm-noise-out* (logand *opm-noise-lfsr* 1)))

(defun opm-noise-level ()
  "the noise at the level of channel 7's last operator"
  (let ((att (min 1023 (+ (aref *opm-eg* 31) (ash (logand (aref *opm-regs* #x7F) #x7F) 3)))))
    (declare (type u16 att))
    (let ((amp (if (>= att 1000) 0 (ash (aref *fm-exp64* (logand att #x3F)) (- (ash att -6))))))
      (declare (type s32 amp))
      (if (= *opm-noise-out* 1) amp (- amp)))))

(defvoice opm-channel (ch 8)
  (:fm out (opm-fm ch))
  (:choose out ((and (= ch 7) (logbitp 7 (aref *opm-regs* #x0F))) :noise (opm-noise-level))
               (t :fm out))
  (:wave out (if (logbitp 6 (aref *opm-regs* (+ #x20 ch))) 1 0) (if (logbitp 7 (aref *opm-regs* (+ #x20 ch))) 1 0)))

(defsoundchip ym2151 :divider 64 :reset (ym2151-reset) :step (ym2151-step) :out ((ym2151-sample-l) (ym2151-sample-r))
  :voices (opm-clocks opm-noise opm-channel) :latch (*opm-out-l* *opm-out-r*) :clip 16)
