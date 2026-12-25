;;;; fm.lisp - shared Yamaha FM synthesis tables, operator maths, ADSR, algorithms and Timer A/B.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Factored core used by src/dev/audio/{ym2151,ym2203,ym2413,ym2610,ym2612}.

(in-package :dev.audio.fm)

(declaim (type (simple-array u16 (64)) *fm-qsin* *fm-exp64*)
         (type (simple-array u8 (4)) *fm-slot-from-reg*))

;; 64-entry quarter-sine table: round(4096 * sin(pi/2 * (i + 0.5) / 64)), 256-step full wave
(defparameter *fm-qsin*
  (make-array 64 :element-type 'u16
              :initial-contents
              '(  50  151  251  352  452  552  651  751  849  948 1045 1142 1239 1334 1429 1523
                1616 1708 1799 1889 1978 2065 2152 2237 2320 2403 2483 2563 2641 2717 2791 2864
                2935 3005 3072 3138 3202 3264 3324 3382 3437 3491 3543 3592 3640 3685 3728 3769
                3808 3844 3878 3910 3939 3966 3991 4013 4033 4050 4065 4077 4086 4092 4096 4096)))

;; 64-entry exponential attenuation table: round(4096 * 2^(-i/64)); full 10-bit atten via shift
(defparameter *fm-exp64*
  (make-array 64 :element-type 'u16
              :initial-contents
              '(4096 4052 4008 3965 3922 3880 3838 3797 3756 3716 3676 3636 3597 3558 3520 3482
                3444 3407 3371 3334 3298 3263 3228 3193 3158 3124 3091 3057 3025 2992 2960 2928
                2896 2865 2834 2804 2773 2743 2714 2685 2656 2627 2599 2571 2543 2516 2489 2462
                2435 2409 2383 2358 2332 2307 2282 2258 2233 2209 2185 2162 2139 2116 2093 2070)))

;; 10-bit full-wave 14-bit sine (-8191..+8191) and 10-bit exponential attenuation (0..4096) tables
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun make-fm-sin10-list ()
    (loop for i below 1024
          collect (round (* 8191.0d0 (sin (/ (* 6.283185307179586d0 i) 1024.0d0))))))
  (defun make-fm-exp10-list ()
    (loop for i below 1024
          collect (if (>= i 1000) 0 (round (* 4096.0d0 (expt 2.0d0 (/ (- i) 64.0d0))))))))

(defmacro define-fm-tables10 ()
  `(progn
     (declaim (type (simple-array (signed-byte 16) (1024)) *fm-sin10*)
              (type (simple-array (unsigned-byte 16) (1024)) *fm-exp10*))
     (defparameter *fm-sin10*
       (make-array 1024 :element-type '(signed-byte 16) :initial-contents ',(make-fm-sin10-list)))
     (defparameter *fm-exp10*
       (make-array 1024 :element-type '(unsigned-byte 16) :initial-contents ',(make-fm-exp10-list)))))

(define-fm-tables10)

;; OPM/OPN internal slot order (0=S1, 1=S2, 2=S3, 3=S4) <-> register group offset (0, 2, 1, 3)
(defparameter *fm-slot-from-reg*
  (make-array 4 :element-type 'u8 :initial-contents '(0 2 1 3)))

(defun fm-reg-slot (slot)
  "convert internal slot (0..3) to OPM/OPN register group index (0, 2, 1, 3)"
  (declare (type u8 slot))
  (aref *fm-slot-from-reg* (logand slot 3)))

;;; ---- Operator waveform, attenuation, feedback & clamping ------------------------------------

(defun fm-sine (phase-idx half-wave)
  "quarter-sine lookup for 8-bit PHASE-IDX (0..255); HALF-WAVE!=0 rectifies negative half"
  (declare (type u32 phase-idx) (type u8 half-wave))
  (let* ((p (logand phase-idx #xFF))
         (neg (>= p 128))
         (q (logand p 127))
         (idx (if (< q 64) q (- 127 q)))
         (v (aref *fm-qsin* idx)))
    (declare (type u32 p q idx) (type s32 v))
    (if neg
        (if (/= half-wave 0) 0 (- v))
        v)))

(defun fm-atten (val atten10 cutoff)
  "apply 10-bit exponential attenuation ATTEN10 (0=0 dB, >=CUTOFF=mute) to signed VAL"
  (declare (type s32 val) (type u32 atten10 cutoff))
  (if (>= atten10 cutoff)
      0
      (let* ((sh (ash atten10 -6))
             (frac (logand atten10 63))
             (gain (aref *fm-exp64* frac))
             (neg (< val 0))
             (av (if neg (- val) val))
             (scaled (ash (* av gain) (- (+ 12 sh)))))
        (declare (type u32 sh frac gain av scaled))
        (if neg (- (the s32 scaled)) (the s32 scaled)))))

(defun fm-sin-eval (phase-8 atten cutoff)
  "evaluate sine at 8-bit PHASE-8 scaled by 10-bit ATTEN (0..1023, muted at >=CUTOFF)"
  (declare (type u8 phase-8) (type u16 atten cutoff))
  (if (>= atten cutoff)
      0
      (let* ((quad (ash phase-8 -6))
             (idx (logand phase-8 #x3F))
             (qidx (if (logbitp 0 quad) (- 63 idx) idx))
             (s (aref *fm-qsin* qidx))
             (e (aref *fm-exp64* (logand atten #x3F)))
             (sh (ash atten -6))
             (mag (ash (ash (* (the u32 s) e) -12) (- sh))))
        (declare (type u8 quad idx qidx sh) (type u16 s e) (type s32 mag))
        (if (logbitp 1 quad) (- mag) mag))))

(defun fm-wave10 (ph att silent)
  "evaluate 14-bit signed sine at 10-bit phase PH scaled by 10-bit ATT (muted at >=SILENT)"
  (declare (type u16 ph att silent))
  (if (>= att silent)
      0
      (let ((v (aref *fm-sin10* ph))
            (e (aref *fm-exp10* att)))
        (declare (type s16 v) (type u16 e))
        (ash (* v e) -12))))

(defun fm-feedback (fb fb0 fb1 shift-base)
  "compute self-feedback modulation from 3-bit FB and last two samples FB0/FB1"
  (declare (type u8 fb shift-base) (type s16 fb0 fb1))
  (if (= fb 0)
      0
      (ash (+ (the s32 fb0) (the s32 fb1)) (- (the s32 fb) (the s32 shift-base)))))

;; the OPN's detune, a row of 32 key codes for each of DT1's four magnitudes ([MAME] 3rdparty/ymfm/src/
;; ymfm_fm.ipp:179-197)
(defparameter *fm-detune-tab*
  (make-array 128 :element-type '(unsigned-byte 8)
              :initial-contents
              '(0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
                0 0 0 0 1 1 1 1 1 1 1 1 2 2 2 2 2 3 3 3 3 4 4 4 5 5 6 6 7 8 8 8
                1 1 1 1 2 2 2 2 2 3 3 3 4 4 4 5 5 6 6 7 8 8 9 10 11 12 13 14 16 16 16 16
                2 2 2 2 2 3 3 3 4 4 4 5 5 6 6 7 8 8 9 10 11 12 13 14 16 17 19 20 22 22 22 22)))
(declaim (type (simple-array (unsigned-byte 8) (128)) *fm-detune-tab*))

(defun fm-keycode (fnum block)
  "the OPN's 5-bit key code of an 11-bit F-number in a block ([MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:299-319)"
  (declare (type u16 fnum) (type u8 block))
  (logior (ash block 2) (ash (logand (ash fnum -10) 1) 1)
          (logand (ash #xFE80 (- (logand (ash fnum -7) #xF))) 1)))

(defun fm-ksr (kc rs)
  "key-scale rate addition from 5-bit key code KC and 2-bit RS (0..3)"
  (declare (type u8 kc rs))
  (ash kc (- rs 3)))

(defun fm-detune (base dt kc)
  "BASE, the increment before MUL, moved by DT1 (bit 2 the sign, bits 1-0 the size) at key code KC, in 17 bits"
  (declare (type u32 base) (type u8 dt kc))
  (let ((d (aref *fm-detune-tab* (logior (ash (logand dt 3) 5) kc))))
    (declare (type u8 d))
    (logand (if (logbitp 2 dt) (- base d) (+ base d)) #x1FFFF)))

(defun fm-mul-inc (base mul)
  "apply 4-bit Yamaha FM frequency multiplier MUL (0 -> 0.5x, 1..15 -> MUL*x) to BASE"
  (declare (type u32 base) (type u8 mul))
  (if (= mul 0) (ash base -1) (* base mul)))

(defun fm-opn-phase-inc (fnum block dt mul pm-delta)
  "20-bit OPN phase increment: (((fnum+pm) << block) >> 1) +/- DT1 (17 bits), scaled by MUL (0 -> 0.5x)"
  (declare (type u16 fnum) (type u8 block dt mul) (type s32 pm-delta))
  (let* ((fn (logand (+ fnum pm-delta) #x7FF))
         (kc (fm-keycode fn block))
         (base (ash (ash (the u32 fn) block) -1))
         (freq (fm-detune base dt kc)))
    (declare (type u16 fn) (type u8 kc) (type u32 base freq))
    (logand (fm-mul-inc freq mul) #xFFFFF)))

;; OPN LFO divider periods in FM samples (reg 22h bits 2..0) and PM quarter-wave table (8 FMS x 8 steps)
(declaim (type (simple-array (unsigned-byte 8) (8)) *fm-lfo-div*)
         (type (simple-array (unsigned-byte 8) (64)) *fm-pm-tab*))

(defparameter *fm-lfo-div*
  (make-array 8 :element-type '(unsigned-byte 8)
              :initial-contents '(108 77 71 67 62 44 8 5)))

(defparameter *fm-pm-tab*
  (make-array 64 :element-type '(unsigned-byte 8)
              :initial-contents
              '(0 0 0 0 0 0 0 0
                0 0 0 0 1 1 1 1
                0 0 0 1 1 1 2 2
                0 0 1 1 2 2 3 3
                0 0 1 2 2 2 3 4
                0 0 2 3 4 4 5 6
                0 0 4 6 8 8 10 12
                0 0 8 12 16 16 20 24)))

(defun fm-lfo-am (on cnt)
  "OPN LFO AM triangle value (0..126) for enable ON and 7-bit counter CNT"
  (declare (type u8 on cnt))
  (if (= on 0)
      0
      (if (< cnt 64) (ash cnt 1) (ash (- 127 cnt) 1))))

(defun fm-lfo-am-atten (on cnt am-en ams)
  "attenuation added by OPN LFO AM when operator AM-EN is 1 at channel sensitivity AMS (0..3)"
  (declare (type u8 on cnt am-en ams))
  (if (= am-en 1)
      (let ((raw (fm-lfo-am on cnt)))
        (declare (type u8 raw))
        (case ams (1 (ash raw -3)) (2 (ash raw -1)) (3 raw) (t 0)))
      0))

(defun fm-lfo-pm-delta (on cnt fnum fms)
  "signed F-number delta from OPN LFO PM for enable ON, 7-bit CNT, 11-bit FNUM and 3-bit FMS"
  (declare (type u8 on cnt fms) (type u16 fnum))
  (if (or (= on 0) (= fms 0))
      0
      (let* ((step (logand (ash cnt -2) #x1F))
             (q (logand step 7))
             (idx (if (logbitp 3 step) (- 7 q) q))
             (mag (aref *fm-pm-tab* (logior (ash fms 3) idx)))
             (delta (ash (* (ash fnum -4) mag) -5)))
        (declare (type u8 step q idx mag) (type s32 delta))
        (if (logbitp 4 step) (- delta) delta))))

(defun fm-clamp16 (v)
  "saturate signed 32-bit sample V to signed 16-bit range [-32768, 32767]"
  (declare (type s32 v))
  (cond ((> v 32767) 32767)
        ((< v -32768) -32768)
        (t v)))

;;; ---- the envelope of the OPM and the OPN -----------------------------------------------------
;;;
;;; [MAME] 3rdparty/ymfm/src/ymfm_fm.ipp:675-745. A rate R of 6 bits (0..63) says at which clocks the level moves and by how
;;; much. The clocks are counted; below 48 only one in 2^(11 - R / 4) is a turn, and R's low two bits say in how many of
;;; eight turns the level moves by 1: four, five, six or seven. From 48 on each clock is a turn and moves it by 1, 2, 4 or 8,
;;; twice that in none, two, four or six of eight.

(defun fm-eg-rate (raw scale)
  "the 6-bit rate of RAW, twice a 5-bit register, with SCALE of the note's key code added; 0 stays"
  (declare (type u8 raw scale))
  (if (= raw 0) 0 (min 63 (+ raw scale))))

(defun fm-eg-inc (rate count)
  "what an envelope at RATE (0..63) moves by at its clock COUNT"
  (declare (type u8 rate) (type u16 count))
  (let* ((octave (ash rate -2))
         (every (ash 1 (- 11 (min 11 octave)))))        ; clocks a turn
    (declare (type u8 octave) (type u16 every))
    (if (or (< rate 2) (/= (logand count (- every 1)) 0))
        0
        (let* ((turn (logand (floor count every) 7))
               ;; the eight turns of each of the four, a bit a turn; below 8 the chip has only the first and the third
               (at (+ turn (* 8 (cond ((>= rate 8) (logand rate 3)) ((>= rate 6) 2) (t 0))))))
          (declare (type u8 turn at))
          (cond ((< rate 48) (if (logbitp at #xFEEEBAAA) 1 0))
                ((< rate 60) (ash (if (logbitp at #xEEAA8800) 2 1) (- octave 12)))
                (t 8))))))

(defun fm-eg-next (eg st count ar d1r d2r d1l rr scale)
  "an envelope's level EG (0 full, 1023 silent) in state ST (0 off, 1 attack, 2 decay, 3 sustain, 4 release) after its clock
COUNT, by the registers' rates and the key's SCALE: (logior (ash state 16) level)"
  (declare (type u16 eg count) (type u8 st ar d1r d2r d1l rr scale))
  (let ((sustain (if (= d1l 15) 992 (* d1l 32))))
    (declare (type u16 sustain))
    (when (and (= st 1) (= eg 0)) (setq st 2))
    (when (and (= st 2) (>= eg sustain)) (setq st 3))
    (let* ((rate (case st
                   (1 (fm-eg-rate (* 2 ar) scale))
                   (2 (fm-eg-rate (* 2 d1r) scale))
                   (3 (fm-eg-rate (* 2 d2r) scale))
                   (t (fm-eg-rate (+ (* 4 rr) 2) scale))))
           (inc (fm-eg-inc rate count)))
      (declare (type u8 rate inc))
      (cond ((/= st 1) (setq eg (min 1023 (+ eg inc))))
            ;; a sixteenth of what is left, INC times; the two highest rates are at 0 since the key went down
            ((< rate 62) (setq eg (- eg (ash (+ (* (+ eg 1) inc) 15) -4)))))
      (when (and (= st 4) (= eg 1023)) (setq st 0))
      (logior (ash (the u32 st) 16) eg))))

(defmacro fm-step-op-eg (levels states op ar d1r d2r d1l rr scale count)
  "one clock of operator OP's envelope in LEVELS and STATES"
  (let ((i (gensym "OP")) (st (gensym "ST")) (r (gensym "RES")))
    `(let* ((,i ,op)
            (,st (aref ,states ,i)))
       (declare (type u8 ,i ,st))
       (when (/= ,st 0)
         (let ((,r (fm-eg-next (aref ,levels ,i) ,st ,count ,ar ,d1r ,d2r ,d1l ,rr ,scale)))
           (declare (type u32 ,r))
           (setf (aref ,levels ,i) (logand ,r #xFFFF)
                 (aref ,states ,i) (ash ,r -16))))
       nil)))

(defun fm-ssg-eg-level (eg ssg inv)
  "operator attenuation EG after SSG-EG inversion when bit 3 of SSG (reg 90h) is set"
  (declare (type u16 eg) (type u8 ssg inv))
  (if (and (logbitp 3 ssg) (= (logxor inv (logand (ash ssg -2) 1)) 1))
      (logand (- #x200 eg) #x3FF)
      eg))

(defun fm-eg-next-ssg (eg st inv count ar d1r d2r d1l rr ssg scale)
  "one clock of an OPN2 envelope with SSG-EG (ST: 0=attack, 1=decay, 2=sustain, 3=release; D1L: 0..14 or 31).
Returns packed u32: bits 0..15=EG, bits 16..17=ST, bit 18=INV, bit 19=1 to reset phase"
  (declare (type u16 eg count) (type u8 st inv ar d1r d2r d1l rr ssg scale))
  (let ((reset-ph 0))
    (declare (type u8 reset-ph))
    ;; SSG-EG update on crossing 0x200 during Decay/Sustain
    (when (and (logbitp 3 ssg) (/= st 0) (/= st 3) (>= eg #x200))
      (if (logbitp 0 ssg)                                   ; Hold
          (progn
            (when (logbitp 1 ssg) (setq inv 1))
            (return-from fm-eg-next-ssg
              (logior (ash (the u32 inv) 18) (ash (the u32 st) 16) #x3FF)))
          (progn
            (if (logbitp 1 ssg)                             ; Alternate
                (setq inv (logxor inv 1))
                (setq reset-ph 1))
            (if (>= (fm-eg-rate (* ar 2) scale) 62)
                (setq eg 0 st 1)
                (setq st 0)))))
    (case st
      (0 (let* ((eff (fm-eg-rate (* ar 2) scale))
                (inc (fm-eg-inc eff count)))
           (declare (type u8 eff inc))
           (when (> inc 0)
             ;; Hardware attack curve: eg += (~eg * inc) >> 4
             (let ((delta (ash (+ (* (+ eg 1) inc) 15) -4)))
               (declare (type u32 delta))
               (if (<= eg delta)
                   (setq eg 0 st 1)
                   (setq eg (- eg delta)))))))
      (1 (let* ((eff (fm-eg-rate (* d1r 2) scale))
                (inc (fm-eg-inc eff count))
                (step (if (logbitp 3 ssg) (ash inc 2) inc))
                (sl (ash d1l 5))
                (next (min 1023 (+ eg step))))
           (declare (type u8 eff inc step) (type u16 sl next))
           (setq eg next)
           (when (>= next sl) (setq st 2))))
      (2 (let* ((eff (fm-eg-rate (* d2r 2) scale))
                (inc (fm-eg-inc eff count))
                (step (if (logbitp 3 ssg) (ash inc 2) inc)))
           (declare (type u8 eff inc step))
           (setq eg (min 1023 (+ eg step)))))
      (t (let* ((eff (fm-eg-rate (+ (* rr 4) 2) scale))
                (inc (fm-eg-inc eff count)))
           (declare (type u8 eff inc))
           (setq eg (min 1023 (+ eg inc))))))
    (logior (ash (the u32 reset-ph) 19) (ash (the u32 inv) 18) (ash (the u32 st) 16) eg)))

(defmacro fm-step-op-eg-ssg (levels states op phases ssg-invs ar d1r d2r d1l rr ssg scale count)
  "one clock of operator OP's envelope with SSG-EG in LEVELS, STATES, PHASES and SSG-INVS"
  (let ((i (gensym "OP")) (r (gensym "RES")))
    `(let* ((,i ,op)
            (,r (fm-eg-next-ssg (aref ,levels ,i) (aref ,states ,i) (aref ,ssg-invs ,i)
                                ,count ,ar ,d1r ,d2r ,d1l ,rr ,ssg ,scale)))
       (declare (type u8 ,i) (type u32 ,r))
       (setf (aref ,levels ,i) (logand ,r #xFFFF)
             (aref ,states ,i) (logand (ash ,r -16) 3)
             (aref ,ssg-invs ,i) (logand (ash ,r -18) 1))
       (when (logbitp 19 ,r) (setf (aref ,phases ,i) 0))
       nil)))

;; the OPM's and OPN's eight connections of four operators: for each, whose outputs modulate the operators 1, 2 and 3,
;; and whose are heard
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *fm-algorithms*
    '(((0) (1)   (2)   (3))
      (()  (0 1) (2)   (3))
      (()  (1)   (0 2) (3))
      ((0) ()    (1 2) (3))
      ((0) ()    (2)   (1 3))
      ((0) (0)   (0)   (1 2 3))
      ((0) ()    ()    (1 2 3))
      (()  ()    ()    (0 1 2 3))))

  (defparameter *fm-sets* nil "(NAME (CH CHANNELS SLOT SLOTS) clause ...) of each DEFFM")

  (defun fm-facts (name word)
    "what the operators of the DEFFM NAME read for WORD: the rest of that clause; :index: (CH CHANNELS SLOT SLOTS)"
    (let ((set (rest (or (assoc name *fm-sets*) (error "no operators ~S (DEFFM)" name)))))
      (if (eq word :index)
          (first set)
          (rest (or (assoc word (rest set)) (error "no ~S in the operators ~S (DEFFM)" word name)))))))

(defmacro fm-eval-4op-alg (alg o0 eval-fn ch &optional (algorithms *fm-algorithms*))
  "evaluate connection ALG of ALGORITHMS given slot-0 output O0 and (EVAL-FN CH SLOT MOD)"
  (let ((outs (loop for nil in (first algorithms) for n from 0 collect (gensym (format nil "O~D" n)))))
    (flet ((sum (slots)
             (let ((v (mapcar (lambda (n) (nth n outs)) slots))) (if (rest v) (cons '+ v) (if v (first v) 0)))))
      `(let ((,(first outs) ,o0) ,@(mapcar (lambda (o) (list o 0)) (rest outs)))
         (declare (type s32 ,@outs))
         (case ,alg
           ,@(loop for a in algorithms for n from 0
                   collect `(,(if (= n (- (length algorithms) 1)) t n)
                             ,@(loop for o in (rest outs) for slot from 1 for modulators in a
                                     collect `(setq ,o (,eval-fn ,ch ,slot ,(sum modulators))))
                             ,(sum (first (last a))))))))))

;;; ---- a chip's operators, declared ------------------------------------------------------------
;;;
;;;   (deffm opm-fm (ch 8 slot 4)
;;;     (:algorithm (logand (aref *opm-regs* (+ #x20 ch)) 7))
;;;     (:feedback (logand (ash (aref *opm-regs* (+ #x20 ch)) -3) 7) 9 *opm-fb0* *opm-fb1*)
;;;     (:phase *opm-phase* *opm-pinc* -2)
;;;     (:level (logand (opm-op #x60) #x7F) *opm-eg* 1000)
;;;     (:envelope *opm-eg-state* fm-step-op-eg AR D1R D2R D1L RR SCALE *opm-eg-cnt*))
;;;
;;;   :algorithm FORM [LIST]    how the operators are connected: which row of *FM-ALGORITHMS*, or of a list like it with a row
;;;                             of any number of operators: two, one after the other, are (((0) (1)))
;;;   :feedback FORM BASE LAST BEFORE   operator 0 on itself: its last two outputs, added and shifted by FORM - BASE
;;;   :phase PHASE INC SHIFT    each operator's 20-bit phase and what it adds a step, an array or a form; a modulator's output
;;;                             goes in shifted
;;;   :level TL EG SILENT [TREMOLO]   TL, 7 bits of 0.75 dB, on the envelope of 10 bits, an array or a form, and TREMOLO
;;;                             added to them; from SILENT on it gives 0
;;;   :envelope STATE STEP RATE...    (STEP EG STATE OP RATE...) moves one envelope: FM-STEP-OP-EG by AR D1R D2R D1L RR, what
;;;                             the note adds to the rates, and the count of the envelopes' clocks. The array EG is
;;;                             :level's, or STATE is (EG STATE)
;;;   and what not every chip has:
;;;   :wave (EVAL ARG...) BITS  an operator is (EVAL PHASE LEVEL SILENT ARG...) by its phase's top BITS; else FM-SIN-EVAL, 8
;;;   :envelope-while COND      the channel's envelopes move in its own step while COND holds, after its phases
;;;   :gate COND                looked at after them: while COND does not hold the channel gives 0 and its feedback stands
;;;
;;; The forms read the registers of channel CH, operator SLOT. Made are (OPM-FM CH), a step of the channel and what it gives:
;;; a voice names it in a line :fm; (OPM-FM-ENVELOPES), a step of all envelopes, without :envelope-while;
;;; (OPM-FM-OPERATOR CH SLOT MODULATION); and with FM-STEP-OP-EG (OPM-FM-KEY CH KEYS), the channel's keys as the chip's
;;; register gives them, a bit an operator: one that goes down starts its operator, one that goes up lets it fade.
;;; The clauses are data: (FM-FACTS NAME WORD) gives them, in the names that (FM-FACTS NAME :INDEX) gives, to whoever plays
;;; the operators on a chip of its own.
(defmacro deffm (name (ch channels slot slots) &rest clauses)
  (let ((operator (intern (format nil "~A-OPERATOR" name))) (envelopes (intern (format nil "~A-ENVELOPES" name)))
        (key (intern (format nil "~A-KEY" name))) (op `(+ (* ,ch ,slots) ,slot)))
    (dolist (c clauses)
      (unless (member (first c) '(:algorithm :feedback :phase :level :envelope :wave :envelope-while :gate))
        (error "DEFFM ~S has no clause ~S" name c))
      (when (/= 1 (count (first c) clauses :key #'first)) (error "DEFFM ~S: ~S is there twice" name (first c))))
    (when (and (integerp channels) (integerp slots) (> (* channels slots) 256))
      (error "DEFFM ~S: ~D channels of ~D operators are more than 256" name channels slots))
    (flet ((clause (word) (rest (or (assoc word clauses) (error "DEFFM ~S: no ~S" name word))))
           (each (&rest forms) `(dotimes (,slot ,slots) ,@forms))
           (operator-of (x) (if (symbolp x) `(aref ,x ,op) x)))
      (destructuring-bind ((algorithm &optional (algorithms *fm-algorithms*)) (fb base last before)
                           (phase inc shift) (tl eg silent &optional tremolo) (state step &rest rates))
          (mapcar #'clause '(:algorithm :feedback :phase :level :envelope))
        (destructuring-bind (((wave &rest args) bits) moving gate)
            (list (or (rest (assoc :wave clauses)) '((fm-sin-eval) 8))
                  (rest (assoc :envelope-while clauses)) (rest (assoc :gate clauses)))
          (when (and (consp eg) (symbolp state))
            (error "DEFFM ~S: :level reads the envelope by ~S, so :envelope begins with (EG STATE), not ~S" name eg state))
          (when (and (eq step 'fm-step-op-eg) (/= (length rates) 7))
            (error "DEFFM ~S: FM-STEP-OP-EG takes AR D1R D2R D1L RR SCALE COUNT, not ~S" name rates))
          (dolist (row algorithms)
            (unless (= (length row) slots)
              (error "DEFFM ~S: ~D operators, but a row of :algorithm has ~D" name slots (length row)))
            (loop for sources in row for op from 1
                  do (unless (every (lambda (s) (< s op)) sources)
                       (error "DEFFM ~S: in the row ~S an operator is read before it has run" name row))))
          (let ((envelope `(,step ,@(if (consp state) state (list eg state)) ,op ,@rates))
                (sound `(let ((o0 (,operator ,ch 0 (fm-feedback ,fb (aref ,last ,ch) (aref ,before ,ch) ,base))))
                          (declare (type s32 o0))
                          (setf (aref ,before ,ch) (aref ,last ,ch)
                                (aref ,last ,ch) o0)
                          (fm-eval-4op-alg ,algorithm o0 ,operator ,ch ,algorithms))))
            `(progn
               (eval-when (:compile-toplevel :load-toplevel :execute)
                 (setq *fm-sets* (cons '(,name (,ch ,channels ,slot ,slots) ,@clauses)
                                       (remove ',name *fm-sets* :key #'car))))
               (defun ,operator (,ch ,slot in)
                 (declare (type u8 ,ch ,slot) (type s32 in))
                 (let ((att (min 1023 (+ ,(operator-of eg) (ash ,tl 3) ,@(when tremolo (list tremolo)))))
                       (ph (logand (+ (ash (aref ,phase ,op) ,(- bits 20)) (ash in ,shift)) ,(- (ash 1 bits) 1))))
                   (declare (type u16 att) (type ,(if (<= bits 8) 'u8 'u16) ph))
                   (,wave ph att ,silent ,@args)))
               ,@(unless moving
                   `((defun ,envelopes ()
                       (dotimes (,ch ,channels) ,(each envelope))
                       nil)))
               ,@(when (eq step 'fm-step-op-eg)
                   (destructuring-bind (levels states) (if (consp state) state (list eg state))
                     `((defun ,key (,ch keys)
                         (declare (type u8 ,ch keys))
                         ,(each `(let ((st (aref ,states ,op)))
                                   (declare (type u8 st))
                                   (cond ((not (logbitp ,slot keys)) (when (/= st 0) (setf (aref ,states ,op) 4)))
                                         ((or (= st 0) (= st 4))
                                          (setf (aref ,phase ,op) 0 (aref ,states ,op) 1)
                                          (when (>= (fm-eg-rate (* 2 ,(first rates)) ,(sixth rates)) 62)
                                            (setf (aref ,levels ,op) 0))))))
                         nil))))
               (defun ,name (,ch)
                 (declare (type u8 ,ch))
                 ,(each `(setf (aref ,phase ,op) (logand (+ (aref ,phase ,op) ,(operator-of inc)) #xFFFFF)))
                 ,@(when moving `((when ,(first moving) ,(each envelope))))
                 ,(if gate `(if ,(first gate) ,sound 0) sound)))))))))

;;; ---- Shared OPM/OPN Timer A (10-bit) & Timer B (8-bit, /16 prescaler) -----------------------

(defstruct (fm-timers (:conc-name fm-timers-))
  (ta-latch 0 :type u16)
  (ta-cnt 0 :type u16)
  (tb-latch 0 :type u16)
  (tb-cnt 0 :type u16)
  (ta-run 0 :type u8)
  (tb-run 0 :type u8)
  (tb-sub 0 :type u8)
  (tctrl 0 :type u8)
  (status 0 :type u8))

(defun fm-timers-reset (tm)
  "reset Timer A/B latches, counters, control and status flags"
  (declare (type fm-timers tm))
  (setf (fm-timers-ta-latch tm) 0 (fm-timers-ta-cnt tm) 0
        (fm-timers-tb-latch tm) 0 (fm-timers-tb-cnt tm) 0
        (fm-timers-ta-run tm) 0 (fm-timers-tb-run tm) 0 (fm-timers-tb-sub tm) 0
        (fm-timers-tctrl tm) 0 (fm-timers-status tm) 0)
  nil)

(defun fm-timers-write-ta-hi (tm v)
  "write Timer A high 8 bits (bits 9..2)"
  (declare (type fm-timers tm) (type u8 v))
  (setf (fm-timers-ta-latch tm) (logior (ash v 2) (logand (fm-timers-ta-latch tm) 3)))
  nil)

(defun fm-timers-write-ta-lo (tm v)
  "write Timer A low 2 bits (bits 1..0)"
  (declare (type fm-timers tm) (type u8 v))
  (setf (fm-timers-ta-latch tm) (logior (logand (fm-timers-ta-latch tm) #x3FC) (logand v 3)))
  nil)

(defun fm-timers-write-tb (tm v)
  "write Timer B 8-bit load value"
  (declare (type fm-timers tm) (type u8 v))
  (setf (fm-timers-tb-latch tm) v)
  nil)

(defun fm-timers-write-ctrl (tm v)
  "write Timer control register (0=LoadA, 1=LoadB, 2=EnA, 3=EnB, 4=RstA, 5=RstB) -> updated status"
  (declare (type fm-timers tm) (type u8 v))
  (when (logbitp 4 v) (setf (fm-timers-status tm) (logand (fm-timers-status tm) #xFE)))
  (when (logbitp 5 v) (setf (fm-timers-status tm) (logand (fm-timers-status tm) #xFD)))
  (let ((new-a (if (logbitp 0 v) 1 0))
        (new-b (if (logbitp 1 v) 1 0)))
    (declare (type u8 new-a new-b))
    (when (and (= new-a 1) (= (fm-timers-ta-run tm) 0))
      (setf (fm-timers-ta-cnt tm) (fm-timers-ta-latch tm)))
    (when (and (= new-b 1) (= (fm-timers-tb-run tm) 0))
      (setf (fm-timers-tb-cnt tm) (fm-timers-tb-latch tm)
            (fm-timers-tb-sub tm) 0))
    (setf (fm-timers-ta-run tm) new-a
          (fm-timers-tb-run tm) new-b
          (fm-timers-tctrl tm) v))
  (fm-timers-status tm))

(defun fm-timers-step (tm)
  "advance Timer A (1x) and Timer B (1/16x) by one FM sample -> updated status"
  (declare (type fm-timers tm))
  (when (= (fm-timers-ta-run tm) 1)
    (let ((c (+ (fm-timers-ta-cnt tm) 1)))
      (declare (type u16 c))
      (if (>= c 1024)
          (progn
            (setf (fm-timers-ta-cnt tm) (fm-timers-ta-latch tm))
            (when (logbitp 2 (fm-timers-tctrl tm))
              (setf (fm-timers-status tm) (logior (fm-timers-status tm) #x01))))
          (setf (fm-timers-ta-cnt tm) c))))
  (when (= (fm-timers-tb-run tm) 1)
    (setf (fm-timers-tb-sub tm) (+ (fm-timers-tb-sub tm) 1))
    (when (>= (fm-timers-tb-sub tm) 16)
      (setf (fm-timers-tb-sub tm) 0)
      (let ((c (+ (fm-timers-tb-cnt tm) 1)))
        (declare (type u16 c))
        (if (>= c 256)
            (progn
              (setf (fm-timers-tb-cnt tm) (fm-timers-tb-latch tm))
              (when (logbitp 3 (fm-timers-tctrl tm))
                (setf (fm-timers-status tm) (logior (fm-timers-status tm) #x02))))
            (setf (fm-timers-tb-cnt tm) c)))))
  (fm-timers-status tm))

(defun fm-timers-irq-p (tm)
  "1 when an enabled Timer A or Timer B overflow flag is pending"
  (declare (type fm-timers tm))
  (if (or (and (logbitp 0 (fm-timers-status tm)) (logbitp 2 (fm-timers-tctrl tm)))
          (and (logbitp 1 (fm-timers-status tm)) (logbitp 3 (fm-timers-tctrl tm))))
      1
      0))
