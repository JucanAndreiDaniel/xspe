;;;; psg.lisp - the Game Boy's four sound channels, behind the registers NR10-NR52: the GBA's sound and the Game Boy's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later AND BSD-2-Clause
;;;; Copyright 2026 Mireille Meyer, Gloria Goertz
;;;;
;;;; The Game Boy's four sound channels, which the GBA's sound makes too (its
;;;; sound is the Game Boy's channels and two FIFOs) [PANDOCS "Audio Overview",
;;;; "Audio Registers", "Audio Details"; GBATEK "GBA Sound Controller"
;;;; *(unverified)*]. Moved here from src/sys/gba/apu.lisp, a port of [NBA]
;;;; Sources/HW/APU's PSG (PSG/*.cc, Registers.cc; its BSD-2-Clause notice
;;;; below), and made Pan Docs' where NBA counted otherwise:
;;;;
;;;; - two square channels (the first with its sweep), the wave channel (32
;;;;   4-bit samples; on the GBA two banks, *PSG-BANKS* 1, the bank not playing
;;;;   the CPU's), the noise channel (a 15- or 7-bit LFSR). Each makes a new
;;;;   sample at its own interval (a square's 16 x (2048 - f) clocks, the
;;;;   wave's 8 x (2048 - f), the noise's (64 << s) x r, half for r 0), in the
;;;;   GBA's clock of 2^24 Hz: the Game Boy's dots count four of them each.
;;;;   PSG-CATCH-UP brings the samples to a time; *PS-SAMPLE* holds each
;;;;   channel's, -128 to 120 (a square's +-8 x its volume, centred as NBA
;;;;   outputs it: the DAC and the high-pass filter in one), 0 when it is off.
;;;;   A square's duty step runs on from where it was (only the sound's power
;;;;   resets it); the wave reads sample 1 first after a trigger and plays its
;;;;   buffer; the noise's LFSR starts at 0, XNOR fed, and a shift of 14 or 15
;;;;   gives it no clock;
;;;; - one frame sequencer for the four (PSG-SEQ-STEP, 512 Hz: the GBA's every
;;;;   32768 clocks, the Game Boy's DIV-APU event): the length timers at even
;;;;   steps, the sweep at 2 and 6, the envelopes at 7, a timer period of 0
;;;;   counted as 8. Pan Docs' "Obscure Behavior": a trigger reloads a length
;;;;   that ran out (63, 255 when it counts and the next step makes no length
;;;;   step), gives the envelope one more step when the next step is 7, checks
;;;;   the sweep's overflow at once; the length enable turned on before a step
;;;;   with no length step makes one; the sweep's direction cleared after a
;;;;   subtraction turns channel 1 off;
;;;; - the registers by their number from NR10 (0) to NR52 (#x16), the Game
;;;;   Boy's own $FF10-$FF26 and the GBA's 060h-084h (each machine maps its
;;;;   addresses): PSG-WRITE-NR and PSG-READ-NR, which gives the bits the channel
;;;;   holds (a machine adds the ones it reads as 1). NR50 and NR51 are kept
;;;;   here for the mixers (*PSG-LEFT*, *PSG-RIGHT*, *PSG-ENABLES*); NR52's
;;;;   master bit is each machine's: PSG-POWER-OFF (the lengths kept on a
;;;;   monochrome console, *PSG-DMG* 1, whose NRx1 lengths PSG-WRITE-LEN takes
;;;;   with the sound off), PSG-POWER-ON.
;;;;
;;;; Not described: the wave RAM accessed while the wave channel plays (the
;;;; monochrome console's same-cycle rule, the others' byte being read), the
;;;; "zombie" volume writes, the wave RAM corruption a monochrome retrigger
;;;; makes, a square's first step after power on.
;;;;
;;;; NanoBoyAdvance's notice: Redistribution and use in source and binary
;;;; forms, with or without modification, are permitted provided that the
;;;; following conditions are met: 1. Redistributions of source code must
;;;; retain the above copyright notice, this list of conditions and the
;;;; following disclaimer. 2. Redistributions in binary form must reproduce
;;;; the above copyright notice, this list of conditions and the following
;;;; disclaimer in the documentation and/or other materials provided with the
;;;; distribution. THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND
;;;; CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT
;;;; NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
;;;; A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
;;;; HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
;;;; SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED
;;;; TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
;;;; PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
;;;; LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
;;;; NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
;;;; SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

(in-package :dev.audio.psg)

(defmacro def4 (name type init) `(defparameter ,name (make-array 4 :element-type ',type :initial-element ,init)))

(defconstant +ps-never+ #xFFFFFFFFFFFFFFFF)


;; the four channels (0, 1 the squares, 2 the wave, 3 the noise)
(declaim (type (simple-array u8 (4)) *ps-on* *len-on* *env-dir* *env-init* *env-div* *env-step* *env-vol*
               *env-active* *ps-dac* *ps-duty* *ps-phase*)
         (type (simple-array u16 (4)) *ps-len* *ps-freq*) (type (simple-array s32 (4)) *ps-sample*)
         (type (simple-array u64 (4)) *ps-next*))
(def4 *ps-on* u8 0)                      ; the channel on: NR52's bit
(def4 *len-on* u8 0)                     ; NRx4 bit 6: the length timer counts
(def4 *ps-len* u16 0)                    ; the length steps left: 64 - t (the wave's 256 - t)
(def4 *env-dir* u8 0)                    ; 1 up
(def4 *env-init* u8 0)
(def4 *env-div* u8 0)                    ; the envelope's period (0: no change)
(def4 *env-step* u8 0)                   ; its timer, a period of 0 counted as 8
(def4 *env-vol* u8 0)
(def4 *env-active* u8 0)                 ; 0 once the volume reached 0 or 15
(def4 *ps-dac* u8 0)                     ; the squares' and the noise's: the envelope's top 5 bits not 0
(def4 *ps-duty* u8 0)
(def4 *ps-phase* u8 0)                   ; a square's duty step; the wave's sample index
(def4 *ps-freq* u16 0)                   ; the squares' (the sweep's current) and the wave's period
(def4 *ps-sample* s32 0)
(def4 *ps-next* u64 +ps-never+)          ; the cycle of the channel's next sample

;; the frame sequencer: the step it makes next, 0-7 (lengths at even steps, the sweep at 2 and 6, envelopes at 7)
(declaim (type u8 *fs-step*))
(defparameter *fs-step* 0)

;; the sweep (channel 0)
(declaim (type u8 *sw-dir* *sw-div* *sw-shift* *sw-step* *sw-active* *sw-neg*) (type u16 *sw-shadow*))
(defparameter *sw-dir* 0)                ; 1 down
(defparameter *sw-div* 0)                ; its pace
(defparameter *sw-shift* 0)              ; its individual step
(defparameter *sw-step* 0)               ; its timer, a pace of 0 counted as 8
(defparameter *sw-active* 0)             ; the enabled flag
(defparameter *sw-shadow* 0)             ; the shadow register
(defparameter *sw-neg* 0)                ; a subtraction was calculated since the trigger

;; the wave channel
(declaim (type u8 *wv-playing* *wv-force* *wv-volume* *wv-dim* *wv-bank* *wv-buf*)
         (type (simple-array u8 (32)) *wv-ram*))
(defparameter *wv-playing* 0)            ; NR30 bit 7: its DAC
(defparameter *wv-force* 0)
(defparameter *wv-volume* 0)
(defparameter *wv-dim* 0)
(defparameter *wv-bank* 0)
(defparameter *wv-buf* 0)                ; the last sample read, which the channel outputs
(defparameter *wv-ram* (make-array 32 :element-type 'u8 :initial-element 0))   ; bank 0, then bank 1

;; the noise channel
(declaim (type u16 *nz-lfsr*) (type u8 *nz-ratio* *nz-shift* *nz-width*))
(defparameter *nz-lfsr* 0)
(defparameter *nz-ratio* 0)
(defparameter *nz-shift* 0)
(defparameter *nz-width* 0)

;; NR50, NR51 and the model
(declaim (type u8 *psg-right* *psg-left* *psg-enables* *psg-banks* *psg-dmg*))
(defparameter *psg-right* 0)             ; NR50 bits 0-2
(defparameter *psg-left* 0)              ; bits 4-6
(defparameter *psg-enables* 0)           ; NR51: the channels right (0-3), left (4-7)
(defparameter *psg-banks* 0)             ; 1: the GBA's two wave banks and NR30's, NR32's bits for them
(defparameter *psg-dmg* 0)               ; 1: a monochrome console's (the lengths kept and written with the sound off)

;;; ---- the channels' parts ------------------------------------------------------------------------------

(defun ps-max (i)
  "channel I's longest length"
  (declare (type u8 i))
  (if (= i 2) 256 64))

(defun period8 (p)
  "a sweep's or an envelope's timer period: 0 counts as 8"
  (declare (type u8 p))
  (if (= p 0) 8 p))

(defun ps-interval (i)
  "the cycles between channel I's samples"
  (declare (type u8 i))
  (case i
    ((0 1) (* 16 (- 2048 (aref *ps-freq* i))))
    (2 (* 8 (- 2048 (aref *ps-freq* 2))))
    (t (let ((n (ash 64 *nz-shift*))) (declare (type u32 n)) (if (= *nz-ratio* 0) (ash n -1) (* n *nz-ratio*))))))

(defun sweep-calc ()
  "the shadow register's next period: plus or minus itself shifted right by the step (a subtraction noted)"
  (let ((d (ash *sw-shadow* (- *sw-shift*))))
    (declare (type u16 d))
    (if (= *sw-dir* 1)
        (progn (setq *sw-neg* 1) (- *sw-shadow* d))
        (+ *sw-shadow* d))))

(defun ps-enabled-p (i)
  "channel I is on (NR52's bit)"
  (declare (type u8 i))
  (= (aref *ps-on* i) 1))

(defun duty-high-p (duty step)
  "the duty cycle's level at STEP: 12.5% 00000001, 25% 10000001, 50% 10000111, 75% 01111110, step 0 first"
  (declare (type u8 duty step))
  (logbitp step (case duty (0 #x80) (1 #x81) (2 #xE1) (t #x7E))))

;;; ---- the channels ---------------------------------------------------------------------------------------
;; Each is brought up to the time NOW: a sample at every time *PS-NEXT* until then, and none after the channel is off.
;; A sample is left in *PS-SAMPLE*, which the machines' mixers read.

(defvoice ps-square (i 2)
  (:every (ps-interval i) :at (aref *ps-next* i) now :while (= (aref *ps-on* i) 1))
  (:held (/= (aref *ps-on* i) 1) (aref *ps-sample* i) 0)
  (:add (aref *ps-phase* i) 1 3)
  (:keep (aref *ps-sample* i))
  (:square (duty-high-p (aref *ps-duty* i) (aref *ps-phase* i))
           (if (= (aref *ps-dac* i) 1) (* 8 (aref *env-vol* i)) 0)))

(defvoice ps-wave ()
  (:every (ps-interval 2) :at (aref *ps-next* 2) now :while (= (aref *ps-on* 2) 1))
  (:held (/= (aref *ps-on* 2) 1) (aref *ps-sample* 2) 0)
  (:add (aref *ps-phase* 2) 1 5)
  ;; two banks played in turn: the other one from each round's first sample
  (:branch (:while (= (aref *ps-phase* 2) 0))
           (:while (= *wv-dim* 1))
           (:toggle *wv-bank*))
  (:let (byte u8 (aref *wv-ram* (+ (ash *wv-bank* 4) (ash (aref *ps-phase* 2) -1)))))
  (:set *wv-buf* (if (= (logand (aref *ps-phase* 2) 1) 0) (ash byte -4) (logand byte 15)))
  (:keep (aref *ps-sample* 2))
  (:wave (- (the s32 *wv-buf*) 8) (* 4 (if (= *wv-force* 1) 3 (case *wv-volume* (0 0) (1 4) (2 2) (t 1))))))

(defvoice ps-noise ()
  (:every (ps-interval 3) :at (aref *ps-next* 3) now :while (= (aref *ps-on* 3) 1))
  (:held (/= (aref *ps-on* 3) 1) (aref *ps-sample* 3) 0)
  ;; 15 bits, XNOR fed; in the short mode the bit fed goes to bit 6 too (set at bit 7, then shifted); no clock at 14, 15
  (:branch (:while (< *nz-shift* 14))
           (:branch (:while (= *nz-width* 1))
                    (:set *nz-lfsr* (logior (logand *nz-lfsr* #xFF7F)
                                            (ash (logxor 1 (logand (logxor *nz-lfsr* (ash *nz-lfsr* -1)) 1)) 7))))
           (:shift *nz-lfsr* :right 15 (logxor 1 (logand (logxor *nz-lfsr* (ash *nz-lfsr* -1)) 1))))
  (:keep (aref *ps-sample* 3))
  (:square (= (logand *nz-lfsr* 1) 1) (if (= (aref *ps-dac* 3) 1) (* 8 (aref *env-vol* 3)) 0)))

(defvoices psg-catch-up (ps-square ps-wave ps-noise) :args ((now u64)))

(defun ps-trigger (i now)
  "channel I's trigger (NRx4 bit 7) at time NOW: on if its DAC is; its length reloaded when it ran out (one less
   when it counts and the next step makes no length step); its period timer, envelope (one more step when the
   next step is 7) and sweep restarted, the sweep's overflow checked at once with a step; the noise's LFSR
   cleared; the wave from its first sample (index 1 read first), its buffer kept"
  (declare (type u8 i) (type u64 now))
  (when (= (aref *ps-len* i) 0)
    (setf (aref *ps-len* i)
          (if (and (= (aref *len-on* i) 1) (= (logand *fs-step* 1) 1)) (- (ps-max i) 1) (ps-max i))))
  (unless (= i 2)
    (setf (aref *env-step* i) (+ (period8 (aref *env-div* i)) (if (= *fs-step* 7) 1 0))
          (aref *env-vol* i) (aref *env-init* i)
          (aref *env-active* i) 1))
  (case i
    (0 (setq *sw-shadow* (aref *ps-freq* 0) *sw-step* (period8 *sw-div*) *sw-neg* 0
             *sw-active* (if (or (/= *sw-div* 0) (/= *sw-shift* 0)) 1 0)))
    (2 (setf (aref *ps-phase* 2) 0)
       (when (= *wv-dim* 1) (setq *wv-bank* 0)))
    (3 (setq *nz-lfsr* 0))
    (t nil))
  (setf (aref *ps-on* i) (if (= i 2) *wv-playing* (aref *ps-dac* i))
        (aref *ps-next* i) (if (= (aref *ps-on* i) 1) (+ now (ps-interval i)) +ps-never+))
  (when (and (= i 0) (/= *sw-shift* 0) (> (sweep-calc) 2047)) (setf (aref *ps-on* 0) 0))
  nil)

(defun ps-reset (i keep-len)
  "channel I cleared, its length too unless KEEP-LEN is 1"
  (declare (type u8 i keep-len))
  (setf (aref *ps-on* i) 0 (aref *len-on* i) 0 (aref *env-dir* i) 0
        (aref *env-init* i) 0 (aref *env-div* i) 0 (aref *env-step* i) 0 (aref *env-vol* i) 0 (aref *env-active* i) 0
        (aref *ps-dac* i) 0 (aref *ps-duty* i) 0 (aref *ps-freq* i) 0 (aref *ps-sample* i) 0
        (aref *ps-next* i) +ps-never+)
  (when (= keep-len 0) (setf (aref *ps-len* i) 0))
  (case i
    (0 (setq *sw-dir* 0 *sw-div* 0 *sw-shift* 0 *sw-step* 0 *sw-active* 0 *sw-shadow* 0 *sw-neg* 0))
    (2 (setq *wv-playing* 0 *wv-force* 0 *wv-volume* 0 *wv-dim* 0 *wv-bank* 0))
    (3 (setq *nz-lfsr* 0 *nz-ratio* 0 *nz-shift* 0 *nz-width* 0))
    (t nil))
  nil)

(defun env-write (i v)
  "NRx2: the envelope's start; its top 5 bits 0 turn the DAC, and so the channel, off"
  (declare (type u8 i v))
  (setf (aref *env-div* i) (logand v 7) (aref *env-dir* i) (bit-at v 3) (aref *env-init* i) (ash v -4)
        (aref *ps-dac* i) (if (/= (ash v -3) 0) 1 0))
  (when (= (aref *ps-dac* i) 0) (setf (aref *ps-on* i) 0))
  nil)

(defun nrx4-write (i v now)
  "NRx4 of channel I: the period's top bits (not the noise's), the length's enable, the trigger. The enable
   turned on before a step that makes no length step makes one at once; it stops the channel at 0 unless it
   triggers"
  (declare (type u8 i v) (type u64 now))
  (let ((was (aref *len-on* i)) (on (bit-at v 6)) (trigger (bit-at v 7)))
    (declare (type u8 was on trigger))
    (unless (= i 3)
      (setf (aref *ps-freq* i) (logior (logand (aref *ps-freq* i) #xFF) (ash (logand v 7) 8))))
    (setf (aref *len-on* i) on)
    (when (and (= was 0) (= on 1) (= (logand *fs-step* 1) 1) (> (aref *ps-len* i) 0))
      (setf (aref *ps-len* i) (- (aref *ps-len* i) 1))
      (when (and (= (aref *ps-len* i) 0) (= trigger 0)) (setf (aref *ps-on* i) 0)))
    (when (= trigger 1) (ps-trigger i now)))
  nil)

;;; ---- the registers by number, NR10 (0) to NR52 (#x16) ---------------------------------------------------
;; A read gives the bits a register holds: a write-only field or register reads 0 here.

(declaim (type u64 *psg-now*))
(defparameter *psg-now* 0)               ; the time of the write that PSG-WRITE-NR makes

;; NR11, NR21, NR31, NR41's length parts
(defdevice psglen :size #x100 :width 8)
(defdevreg psglen length (#x01 :count 4 :stride 5) :access :wo :keep 0
  :write ((setf (aref *ps-len* i) (- (ps-max i) (if (= i 2) v (logand v 63))))))
(define-device-access psglen)

(defun psg-write-len (n v)
  "the length part of NR11, NR21, NR31 or NR41 (N 1, 6, #x0B, #x10): what a monochrome console takes with the
   sound off"
  (declare (type u8 n v))
  (psglen-write n v)
  nil)

(defun sweep-write (v)
  "NR10; the direction cleared after a subtraction turns channel 1 off"
  (declare (type u8 v))
  (when (and (= *sw-neg* 1) (= *sw-dir* 1) (= (bit-at v 3) 0)) (setf (aref *ps-on* 0) 0))
  (setq *sw-shift* (logand v 7) *sw-dir* (bit-at v 3) *sw-div* (bit-field v 4 3))
  nil)

(defun period-low (i v)
  (declare (type u8 i v))
  (setf (aref *ps-freq* i) (logior (logand (aref *ps-freq* i) #x700) v))
  nil)

(defdevice psg :size #x100 :width 8)
(defdevreg psg nr10 #x00 :fields ((shift 0 3 :is *sw-shift*) (down 3 1 :is *sw-dir*) (pace 4 3 :is *sw-div*))
  :write ((sweep-write v)))
(defdevreg psg nr11 (#x01 :count 2 :stride 5) :fields ((duty 6 2 :is (aref *ps-duty* i)))
  :write ((psg-write-len (+ 1 (* 5 i)) v) (setf (aref *ps-duty* i) (ash v -6))))
(defdevreg psg nr12 (#x02 :count 2 :stride 5)
  :fields ((pace 0 3 :is (aref *env-div* i)) (up 3 1 :is (aref *env-dir* i)) (volume 4 4 :is (aref *env-init* i)))
  :write ((env-write i v)))
(defdevreg psg nr13 (#x03 :count 2 :stride 5) :access :wo :keep 0 :write ((period-low i v)))
(defdevreg psg nr14 (#x04 :count 4 :stride 5) :fields ((length-on 6 1 :is (aref *len-on* i)))
  :write ((nrx4-write i v *psg-now*)))
;; the wave channel; bits 5 and 6 are the GBA's two banks'
(defdevreg psg nr30 #x0A
  :fields ((two-banks 5 1 :is (if (= *psg-banks* 1) *wv-dim* 0)) (bank 6 1 :is (if (= *psg-banks* 1) *wv-bank* 0))
           (on 7 1 :is *wv-playing*))
  :write ((setq *wv-playing* (bit-at v 7))
          (when (= *wv-playing* 0) (setf (aref *ps-on* 2) 0))
          (when (= *psg-banks* 1) (setq *wv-dim* (bit-at v 5) *wv-bank* (bit-at v 6)))))
(defdevreg psg nr32 #x0C :fields ((volume 5 2 :is *wv-volume*) (force 7 1 :is *wv-force*))
  :write ((setq *wv-volume* (bit-field v 5 2) *wv-force* (if (= *psg-banks* 1) (bit-at v 7) 0))))
(defdevreg psg nr31 #x0B :access :wo :keep 0 :write ((psg-write-len #x0B v)))
(defdevreg psg nr33 #x0D :access :wo :keep 0 :write ((period-low 2 v)))
;; the noise channel
(defdevreg psg nr41 #x10 :access :wo :keep 0 :write ((psg-write-len #x10 v)))
(defdevreg psg nr42 #x11
  :fields ((pace 0 3 :is (aref *env-div* 3)) (up 3 1 :is (aref *env-dir* 3)) (volume 4 4 :is (aref *env-init* 3)))
  :write ((env-write 3 v)))
(defdevreg psg nr43 #x12 :fields ((ratio 0 3 :is *nz-ratio*) (width7 3 1 :is *nz-width*) (shift 4 4 :is *nz-shift*))
  :write ((setq *nz-ratio* (logand v 7) *nz-width* (bit-at v 3) *nz-shift* (ash v -4))))
;; the mixers' and the status
(defdevreg psg nr50 #x14 :fields ((right 0 3 :is *psg-right*) (left 4 3 :is *psg-left*))
  :write ((setq *psg-right* (logand v 7) *psg-left* (bit-field v 4 3))))
(defdevreg psg nr51 #x15 :place *psg-enables*)
(defdevreg psg nr52 #x16 :access :ro
  :fields ((on1 0 1 :is (aref *ps-on* 0)) (on2 1 1 :is (aref *ps-on* 1)) (on3 2 1 :is (aref *ps-on* 2))
           (on4 3 1 :is (aref *ps-on* 3))))
(define-device-access psg)

(defun psg-read-nr (n)
  "the bits register NR N holds (a write-only field reads 0 here)"
  (declare (type u8 n))
  (psg-read n))

(defun psg-write-nr (n v now)
  "V written to register NR N at time NOW (the samples brought there first); NR52's master bit is the machine's
   (PSG-POWER-OFF, PSG-POWER-ON)"
  (declare (type u8 n v) (type u64 now))
  (psg-catch-up now)
  (setq *psg-now* now)
  (psg-write n v)
  nil)

;;; ---- the frame sequencer --------------------------------------------------------------------------------
;; S is the step that it makes now, 0-7.

(defvoice ps-length (i 4)               ; the length timers at even steps: each stops its channel when it runs out
  (:while (= (logand s 1) 0))
  (:while (= (aref *len-on* i) 1))
  (:while (> (aref *ps-len* i) 0))
  (:every 0 :down (aref *ps-len* i))
  (:set (aref *ps-on* i) 0))

(defvoice ps-sweep ()                   ; at steps 2 and 6; at its timer's end, enabled with a pace, a new period, checked
  (:while (or (= s 2) (= s 6)))         ; for overflow, written back with a step, and checked again
  (:every (period8 *sw-div*) :down *sw-step*)
  (:while (and (= *sw-active* 1) (/= *sw-div* 0)))
  (:let (new s32 (sweep-calc)))
  (:branch (:while (> new 2047))
           (:set (aref *ps-on* 0) 0))
  (:branch (:while (and (<= new 2047) (/= *sw-shift* 0)))
           (:set *sw-shadow* new)
           (:set (aref *ps-freq* 0) new)
           (:while (> (sweep-calc) 2047))
           (:set (aref *ps-on* 0) 0)))

(defvoice ps-envelope (i 4)             ; at step 7, the wave has none: a volume step at its timer's end unless the period is 0
  (:while (= s 7))
  (:while (/= i 2))
  (:every (period8 (aref *env-div* i)) :down (aref *env-step* i))
  (:while (and (= (aref *env-active* i) 1) (/= (aref *env-div* i) 0)))
  (:branch (:while (= (aref *env-dir* i) 1))
           (:branch (:while (>= (aref *env-vol* i) 15))
                    (:set (aref *env-active* i) 0))
           (:while (< (aref *env-vol* i) 15))
           (:set (aref *env-vol* i) (+ (aref *env-vol* i) 1)))
  (:branch (:while (/= (aref *env-dir* i) 1))
           (:branch (:while (<= (aref *env-vol* i) 0))
                    (:set (aref *env-active* i) 0))
           (:while (> (aref *env-vol* i) 0))
           (:set (aref *env-vol* i) (- (aref *env-vol* i) 1))))

(defvoices psg-sequence (ps-length ps-sweep ps-envelope) :args ((s u8)))

(defun psg-seq-step (now)
  "the frame sequencer's step at time NOW, the channels brought there first"
  (declare (type u64 now))
  (psg-catch-up now)
  (psg-sequence *fs-step*)
  (setq *fs-step* (logand (+ *fs-step* 1) 7))
  nil)

(defun psg-power-off ()
  "the sound's master off: every channel and NR10-NR51 cleared, the lengths kept on a monochrome console; the
   wave RAM kept"
  (dotimes (i 4) (ps-reset i *psg-dmg*))
  (setq *psg-right* 0 *psg-left* 0 *psg-enables* 0)
  nil)

(defun psg-power-on ()
  "the sound's master on: the sequencer's next step 0, the duty steps and the wave's buffer 0"
  (setq *fs-step* 0 *wv-buf* 0)
  (dotimes (i 4) (setf (aref *ps-phase* i) 0))
  nil)

(defun psg-reset ()
  "every channel and register cleared, the lengths too (the machine's power on); the wave RAM kept"
  (dotimes (i 4) (ps-reset i 0))
  (setq *psg-right* 0 *psg-left* 0 *psg-enables* 0)
  (psg-power-on)
  nil)
