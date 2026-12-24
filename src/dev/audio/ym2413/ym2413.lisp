;;;; ym2413.lisp - Yamaha YM2413 (OPLL) 9-ch 2-op FM + 5-ch rhythm synthesizer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared FM chip used by MSX-MUSIC (FM-PAC), Master System FM Sound Unit,
;;;; Sega/Konami/Jaleco/CAVE arcade hardware, and VRC7-class boards.
;;;;
;;;; Register map (00h..38h):
;;;;   00h..07h  Custom instrument patch 0 (mod/car AM/VIB/EG/KSR/MULT, KSL/TL, DC/FB, AR/DR, SL/RR)
;;;;   0Eh       Rhythm control (bit 5=Rhythm mode, bits 4..0=BD/SD/TOM/TCY/HH key-on)
;;;;   10h..18h  F-Number low 8 bits (ch 0..8)
;;;;   20h..28h  SUS(5), Key-On(4), Block(3..1), F-Number MSB(0)
;;;;   30h..38h  Instrument (7..4: 0=custom, 1..15=ROM patches) & Volume (3..0: 0=max..15=mute)

(in-package :dev.audio.ym2413)

(declaim (type (simple-array u8 (64)) *opll-regs*)
         (type (simple-array u8 (128)) *opll-patches*)
         (type (simple-array u8 (16)) *opll-mult*)
         (type (simple-array u32 (18)) *opll-phase*)
         (type (simple-array u16 (18)) *opll-eg*)
         (type (simple-array u8 (18)) *opll-eg-state*)
         (type (simple-array s16 (9)) *opll-fb0* *opll-fb1*)
         (type (simple-array u16 (5)) *opll-rhy-env*)
         (type (simple-array u32 (5)) *opll-rhy-phase*)
         (type u8 *opll-addr* *opll-eg-div* *opll-rhy-prev*)
         (type u32 *opll-noise*)
         (type s32 *opll-out*)
         (type u64 *opll-writes*))

;; YM2413 frequency multiplier table (x2 fixed-point: 1=0.5, 2=1, 4=2, ..., 30=15)
(defparameter *opll-mult*
  (make-array 16 :element-type 'u8
              :initial-contents '(1 2 4 6 8 10 12 14 16 18 20 20 24 24 30 30)))

;; 16 x 8-byte patch table: 0=custom (read from *opll-regs* 0..7), 1..15=Yamaha YM2413 ROM presets
;; (Violin, Guitar, Piano, Flute, Clarinet, Oboe, Trumpet, Organ, Horn, Synth,
;;  Harpsichord, Vibraphone, Synth Bass, Acoustic Bass, Electric Guitar)
(defparameter *opll-patches*
  (make-array 128 :element-type 'u8
              :initial-contents
              '(;; 0: User/custom placeholder
                #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00
                ;; 1: Violin
                #x71 #x61 #x1E #x17 #xD0 #x78 #x00 #x17
                ;; 2: Guitar
                #x13 #x41 #x1A #x0D #xD8 #xF7 #x23 #x13
                ;; 3: Piano
                #x13 #x01 #x99 #x00 #xF2 #xC4 #x21 #x23
                ;; 4: Flute
                #x11 #x61 #x0E #x07 #x8D #x64 #x70 #x27
                ;; 5: Clarinet
                #x32 #x21 #x1E #x06 #xE1 #x76 #x01 #x28
                ;; 6: Oboe
                #x31 #x22 #x16 #x05 #xE0 #x71 #x00 #x18
                ;; 7: Trumpet
                #x21 #x61 #x1D #x07 #x82 #x81 #x11 #x07
                ;; 8: Organ
                #x33 #x21 #x2D #x13 #xB0 #x70 #x00 #x07
                ;; 9: Horn
                #x61 #x61 #x1B #x06 #x64 #x65 #x10 #x17
                ;; 10: Synthesizer
                #x41 #x61 #x0B #x18 #x85 #xF0 #x81 #x07
                ;; 11: Harpsichord
                #x33 #x01 #x83 #x11 #xEA #xEF #x10 #x04
                ;; 12: Vibraphone
                #x17 #xC1 #x24 #x07 #xF8 #xF8 #x22 #x12
                ;; 13: Synth Bass
                #x61 #x50 #x0C #x05 #xC2 #xF5 #x20 #x42
                ;; 14: Acoustic Bass
                #x01 #x01 #x55 #x03 #xC9 #x95 #x03 #x02
                ;; 15: Electric Guitar
                #x61 #x41 #x89 #x03 #xF1 #xE4 #xC0 #x13)))

(defparameter *opll-regs* (make-array 64 :element-type 'u8 :initial-element 0))
(defparameter *opll-phase* (make-array 18 :element-type 'u32 :initial-element 0))
(defparameter *opll-eg* (make-array 18 :element-type 'u16 :initial-element 1023))
(defparameter *opll-eg-state* (make-array 18 :element-type 'u8 :initial-element 0))
(defparameter *opll-fb0* (make-array 9 :element-type 's16 :initial-element 0))
(defparameter *opll-fb1* (make-array 9 :element-type 's16 :initial-element 0))
(defparameter *opll-rhy-env* (make-array 5 :element-type 'u16 :initial-element 1023))
(defparameter *opll-rhy-phase* (make-array 5 :element-type 'u32 :initial-element 0))

(defparameter *opll-addr* 0)
(defparameter *opll-eg-div* 0)
(defparameter *opll-rhy-prev* 0)
(defparameter *opll-noise* 1)
(defparameter *opll-out* 0)
(defparameter *opll-writes* 0)

(defun ym2413-reset ()
  "reset Yamaha YM2413 OPLL state"
  (dotimes (i 64) (setf (aref *opll-regs* i) 0))
  (dotimes (i 18)
    (setf (aref *opll-phase* i) 0
          (aref *opll-eg* i) 1023
          (aref *opll-eg-state* i) 0))
  (dotimes (i 9)
    (setf (aref *opll-fb0* i) 0
          (aref *opll-fb1* i) 0))
  (dotimes (i 5)
    (setf (aref *opll-rhy-env* i) 1023
          (aref *opll-rhy-phase* i) 0))
  (setq *opll-addr* 0 *opll-eg-div* 0 *opll-rhy-prev* 0
        *opll-noise* #x400001 *opll-out* 0 *opll-writes* 0)
  nil)

(defun opll-patch-byte (inst idx)
  "read byte IDX (0..7) of instrument INST (0=custom regs 0..7, 1..15=ROM table)"
  (declare (type u32 inst idx))
  (if (= inst 0)
      (aref *opll-regs* (logand idx 7))
      (aref *opll-patches* (+ (ash (logand inst #x0F) 3) (logand idx 7)))))

(defun ym2413-write-addr (reg)
  (declare (type u8 reg))
  (setq *opll-addr* (logand reg #x3F)
        *opll-writes* (+ *opll-writes* 1))
  nil)

(defdevice opll-reg :size #x40 :width 8)
;; 00h..07h: the custom instrument's eight bytes
(defdevreg opll-reg custom (0 :count 8) :place (aref *opll-regs* i))
(defdevreg opll-reg rhythm #x0E :place (aref *opll-regs* #x0E)
  ;; in rhythm mode a rising edge of bits 4..0 triggers BD(0), SD(1), TOM(2), TCY(3), HH(4)
  :write ((let ((prev *opll-rhy-prev*))
            (declare (type u8 prev))
            (setq *opll-rhy-prev* v)
            (when (/= (logand v #x20) 0)
              (dotimes (k 5)
                (let ((bit (ash 1 (- 4 k))))
                  (declare (type u8 bit))
                  (when (and (/= (logand v bit) 0) (= (logand prev bit) 0))
                    (setf (aref *opll-rhy-env* k) 0
                          (aref *opll-rhy-phase* k) 0))))))))
(defdevreg opll-reg fnum-low (#x10 :count 9) :place (aref *opll-regs* (+ #x10 i)))
(defdevreg opll-reg key (#x20 :count 9) :place (aref *opll-regs* (+ #x20 i))
  :write ((let* ((old-on (logand old #x10))
                 (new-on (logand v #x10))
                 (s0 (ash i 1))
                 (s1 (+ s0 1)))
            (declare (type u32 old-on new-on s0 s1))
            (cond
              ((and (= old-on 0) (/= new-on 0))
               ;; Key-On: start attack on modulator and carrier
               (setf (aref *opll-phase* s0) 0
                     (aref *opll-phase* s1) 0
                     (aref *opll-eg-state* s0) 1
                     (aref *opll-eg-state* s1) 1)
               (when (>= (aref *opll-eg* s0) 512) (setf (aref *opll-eg* s0) 512))
               (when (>= (aref *opll-eg* s1) 512) (setf (aref *opll-eg* s1) 512)))
              ((and (/= old-on 0) (= new-on 0))
               ;; Key-Off: move active slots to release
               (when (/= (aref *opll-eg-state* s0) 0) (setf (aref *opll-eg-state* s0) 4))
               (when (/= (aref *opll-eg-state* s1) 0) (setf (aref *opll-eg-state* s1) 4)))))))
(defdevreg opll-reg instrument-volume (#x30 :count 9) :place (aref *opll-regs* (+ #x30 i)))
(define-device-access opll-reg)

(defun ym2413-write-data (val)
  (declare (type u8 val))
  (setq *opll-writes* (+ *opll-writes* 1))
  (opll-reg-write *opll-addr* val)
  nil)

;; the two ports: even the register's index, odd its data
(defdevice opll-port :size 2 :width 8)
(defdevreg opll-port address 0 :access :wo :keep 0 :write ((ym2413-write-addr v)))
(defdevreg opll-port data    1 :access :wo :keep 0 :write ((ym2413-write-data v)))
(define-device-access opll-port)

(defun ym2413-write (port val)
  "2-port write interface: even port = register address, odd port = register data"
  (declare (type u32 port) (type u8 val))
  (opll-port-write port val)
  nil)

(defun opll-step-slot-eg (slot ar dr sl rr eg-type sus)
  (declare (type u32 slot ar dr sl rr eg-type sus))
  (let ((st (aref *opll-eg-state* slot))
        (lvl (aref *opll-eg* slot)))
    (declare (type u8 st) (type u32 lvl))
    (cond
      ((= st 1) ; Attack
       (let ((step (if (= ar 0) 0 (if (>= ar 15) 1024 (ash 1 (min 9 (ash ar -1)))))))
         (declare (type u32 step))
         (if (<= lvl step)
             (setf (aref *opll-eg* slot) 0 (aref *opll-eg-state* slot) 2)
             (setf (aref *opll-eg* slot) (- lvl step)))))
      ((= st 2) ; Decay
       (let ((target (ash sl 5))
             (step (if (= dr 0) 0 (max 1 (ash 1 (max 0 (- (ash dr -1) 2)))))))
         (declare (type u32 target step))
         (let ((nl (min 1023 (+ lvl step))))
           (declare (type u32 nl))
           (setf (aref *opll-eg* slot) nl)
           (when (>= nl target)
             (setf (aref *opll-eg-state* slot) (if (/= eg-type 0) 3 4))))))
      ((= st 3) ; Sustain (percussive=0 decays in state 4, sustained=1 holds)
       nil)
      ((= st 4) ; Release
       (let* ((eff-rr (if (/= sus 0) 5 rr))
              (step (if (= eff-rr 0) 1 (max 1 (ash 1 (max 0 (- (ash eff-rr -1) 1)))))))
         (declare (type u32 eff-rr step))
         (let ((nl (min 1023 (+ lvl step))))
           (declare (type u32 nl))
           (setf (aref *opll-eg* slot) nl)
           (when (>= nl 1023)
             (setf (aref *opll-eg-state* slot) 0)))))))
  nil)

;;; ---- the two operators, as DEFFM asks for them ------------------------------------------------------------------

(defmacro opll-patch (ch idx)
  "byte IDX of channel CH's instrument"
  `(opll-patch-byte (logand (ash (aref *opll-regs* (+ #x30 ,ch)) -4) #x0F) ,idx))

(defun opll-inc (ch slot)
  "what operator SLOT of channel CH goes on by: F-number and block, times its multiplier"
  (declare (type u32 ch slot))
  (let* ((r20 (aref *opll-regs* (+ #x20 ch)))
         (fnum (logior (aref *opll-regs* (+ #x10 ch)) (ash (logand r20 1) 8)))
         (base (ash fnum (logand (ash r20 -1) 7))))
    (declare (type u32 r20 fnum base))
    (ash (* base (aref *opll-mult* (logand (opll-patch ch slot) #x0F))) -2)))

(defun opll-wave (ph att silent half)
  "the sine at 8-bit phase PH, its negative half cut when HALF is 1, attenuated; silent from SILENT on"
  (declare (type u32 ph att silent) (type u8 half))
  (fm-atten (fm-sine ph half) att silent))

(defmacro opll-eg-op (egs states op ar dr sl rr eg-type sus)
  "OPLL-STEP-SLOT-EG in the order that DEFFM calls it; its arrays are the two it names"
  (declare (ignore egs states))
  `(opll-step-slot-eg ,op ,ar ,dr ,sl ,rr ,eg-type ,sus))

;; The feedback goes in unshifted and the modulator's output >> 4: said as FB 5 with the input shifted -4, which is
;; the same floor. The modulator's output is kept in the feedback as it is: a quarter sine times its attenuation
;; never leaves 16 bits, so the clamp that stood there never acted.
(deffm opll-fm (ch 9 slot 2)
  (:algorithm 0 (((0) (1))))
  (:feedback (logand (opll-patch ch 3) 7) 5 *opll-fb0* *opll-fb1*)
  (:phase *opll-phase* (opll-inc ch slot) -4)
  (:level (if (= slot 0) (logand (opll-patch ch 2) #x3F) (ash (logand (aref *opll-regs* (+ #x30 ch)) #x0F) 2))
          *opll-eg* 768)
  (:wave (opll-wave (logand (ash (opll-patch ch 3) (- (+ 3 slot))) 1)) 8)
  (:envelope *opll-eg-state* opll-eg-op
             (ash (opll-patch ch (+ 4 slot)) -4) (logand (opll-patch ch (+ 4 slot)) #x0F)
             (ash (opll-patch ch (+ 6 slot)) -4) (logand (opll-patch ch (+ 6 slot)) #x0F)
             (logand (ash (opll-patch ch slot) -5) 1) (logand (ash (aref *opll-regs* (+ #x20 ch)) -5) 1))
  (:envelope-while (= *opll-eg-div* 0))
  (:gate (/= (aref *opll-eg-state* (+ (* ch 2) 1)) 0)))

;;; ---- the voices: nine melodic channels, or six and the five drums -------------------------------------------------

(defmacro opll-rhythm-p () `(logbitp 5 (aref *opll-regs* #x0E)))

(defvoice opll-clock ()                 ; the envelopes every fourth sample
  (:set *opll-eg-div* (logand (+ *opll-eg-div* 1) 3)))

(defvoice opll-noise ()                 ; goes on only while the drums are on; clocked after them
  (:while (opll-rhythm-p))
  (:shift *opll-noise* :right 23
          (logand (logxor *opll-noise* (ash *opll-noise* -14) (ash *opll-noise* -15) (ash *opll-noise* -22)) 1)))

(defvoice opll-drum-decay (k 5)         ; BD, SD, TOM, TCY, HH, each at its own rate
  (:while (opll-rhythm-p))
  (:while (= *opll-eg-div* 0))
  (:while (< (aref *opll-rhy-env* k) 1023))
  (:set (aref *opll-rhy-env* k)
        (min 1023 (+ (aref *opll-rhy-env* k) (cond ((= k 0) 10) ((= k 1) 18) ((= k 2) 14) ((= k 3) 8) (t 24))))))

(defvoice opll-channel (ch 9)
  (:while (or (< ch 6) (not (opll-rhythm-p))) :silent)
  (:fm out (opll-fm ch))
  (:wave out 1))

(defvoice opll-bd ()                    ; a low sine
  (:while (and (opll-rhythm-p) (< (aref *opll-rhy-env* 0) 768)) :silent)
  (:set (aref *opll-rhy-phase* 0) (logand (+ (aref *opll-rhy-phase* 0) 1400) #xFFFFF))
  (:level (opll-wave (ash (aref *opll-rhy-phase* 0) -12)
                     (+ (aref *opll-rhy-env* 0) (ash (logand (aref *opll-regs* #x36) #x0F) 5)) 768 0)))

(defvoice opll-sd ()                    ; noise
  (:while (and (opll-rhythm-p) (< (aref *opll-rhy-env* 1) 768)) :silent)
  (:square (logbitp 0 *opll-noise*)
           (fm-atten 3072 (+ (aref *opll-rhy-env* 1) (ash (logand (aref *opll-regs* #x37) #x0F) 5)) 768)))

(defvoice opll-tom ()                   ; a middle sine
  (:while (and (opll-rhythm-p) (< (aref *opll-rhy-env* 2) 768)) :silent)
  (:set (aref *opll-rhy-phase* 2) (logand (+ (aref *opll-rhy-phase* 2) 3200) #xFFFFF))
  (:level (opll-wave (ash (aref *opll-rhy-phase* 2) -12)
                     (+ (aref *opll-rhy-env* 2) (ash (logand (ash (aref *opll-regs* #x38) -4) #x0F) 5)) 768 0)))

(defvoice opll-tcy ()                   ; metallic noise
  (:while (and (opll-rhythm-p) (< (aref *opll-rhy-env* 3) 768)) :silent)
  (:square (logbitp 0 *opll-noise*)
           (fm-atten 2400 (+ (aref *opll-rhy-env* 3) (ash (logand (aref *opll-regs* #x38) #x0F) 5)) 768)))

(defvoice opll-hh ()
  (:while (and (opll-rhythm-p) (< (aref *opll-rhy-env* 4) 768)) :silent)
  (:square (logbitp 0 *opll-noise*)
           (fm-atten 2000 (+ (aref *opll-rhy-env* 4) (ash (logand (ash (aref *opll-regs* #x37) -4) #x0F) 5)) 768)))

;; one FM sample a step (~49716 Hz at 3.579545 MHz / 72); the mix is halved and clipped to 16 bits
(defsoundchip ym2413 :divider 72 :reset (ym2413-reset) :step (ym2413-step) :out ((ym2413-sample))
  :voices (opll-clock opll-drum-decay
           (:shift -1 opll-channel opll-bd opll-sd opll-tom opll-tcy opll-hh)
           opll-noise)        ; last: the drums read its bit before it moves
  :latch *opll-out* :clip 16)
