;;;; fm.lisp - shared Yamaha FM synthesis tables, operator maths, ADSR, algorithms and Timer A/B.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Factored core used by src/dev/audio/{ym2151,ym2203,ym2413,ym2610}.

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

(defun fm-clamp16 (v)
  "saturate signed 32-bit sample V to signed 16-bit range [-32768, 32767]"
  (declare (type s32 v))
  (cond ((> v 32767) 32767)
        ((< v -32768) -32768)
        (t v)))

;;; ---- Shared 4-op key-on/off, OPM/OPN ADSR envelope & phase stepping -------------------------

(defmacro fm-key-slots (phase-arr eg-state-arr ch val bit-base)
  "apply 4-slot Key On/Off bits at BIT-BASE..BIT-BASE+3 of VAL to channel CH"
  (let ((c (gensym "CH")) (v (gensym "VAL")) (slot (gensym "SLOT")) (op (gensym "OP")))
    `(let ((,c ,ch) (,v ,val))
       (declare (type u8 ,c ,v))
       (dotimes (,slot 4)
         (let ((,op (+ (* ,c 4) ,slot)))
           (declare (type u8 ,op))
           (if (logbitp (+ ,slot ,bit-base) ,v)
               (when (or (= (aref ,eg-state-arr ,op) 0) (= (aref ,eg-state-arr ,op) 4))
                 (setf (aref ,phase-arr ,op) 0
                       (aref ,eg-state-arr ,op) 1))
               (when (and (/= (aref ,eg-state-arr ,op) 0) (/= (aref ,eg-state-arr ,op) 4))
                 (setf (aref ,eg-state-arr ,op) 4)))))
       nil)))

(defun fm-step-op-eg-val (eg st ar d1r d2r d1l-raw rr)
  "advance one OPM/OPN operator ADSR envelope -> packed (logior (ash next-st 16) next-eg)"
  (declare (type u16 eg) (type u8 st ar d1r d2r d1l-raw rr))
  (let ((d1l (if (= d1l-raw 15) 992 (* d1l-raw 32)))
        (neg eg)
        (nst st))
    (declare (type u16 d1l neg) (type u8 nst))
    (case st
      (0 nil)
      (1 ;; Attack (exponential toward 0)
       (if (>= ar 31)
           (setq neg 0 nst 2)
           (when (> ar 0)
             (let* ((rsh (- 5 (min 5 (ash ar -2))))
                    (step (max 1 (ash (+ eg 16) (- rsh)))))
               (declare (type u8 rsh) (type u16 step))
               (setq neg (if (> eg step) (- eg step) 0))
               (when (= neg 0) (setq nst 2))))))
      (2 ;; Decay 1 (linear toward D1L)
       (let ((inc (if (= d1r 0) 0 (max 1 (ash 1 (min 5 (ash d1r -2)))))))
         (declare (type u16 inc))
         (setq neg (min 1023 (+ eg inc)))
         (when (>= neg d1l) (setq nst 3))))
      (3 ;; Decay 2 / Sustain (linear toward 1023)
       (when (> d2r 0)
         (let ((inc (max 1 (ash 1 (min 5 (ash d2r -2))))))
           (declare (type u16 inc))
           (setq neg (min 1023 (+ eg inc)))
           (when (>= neg 1023) (setq nst 0)))))
      (t ;; Release (linear toward 1023)
       (let ((inc (max 1 (ash 1 (min 5 (ash (+ (* rr 2) 1) -2))))))
         (declare (type u16 inc))
         (setq neg (min 1023 (+ eg inc)))
         (when (>= neg 1023) (setq nst 0)))))
    (logior (ash (the u32 nst) 16) neg)))

(defmacro fm-step-op-eg (eg-arr eg-state-arr op ar d1r d2r d1l-raw rr)
  "advance operator OP in EG-ARR / EG-STATE-ARR using OPM/OPN 4-state ADSR"
  (let ((i (gensym "OP")) (st (gensym "ST")) (r (gensym "RES")))
    `(let* ((,i ,op)
            (,st (aref ,eg-state-arr ,i)))
       (declare (type u8 ,i ,st))
       (when (/= ,st 0)
         (let ((,r (fm-step-op-eg-val (aref ,eg-arr ,i) ,st ,ar ,d1r ,d2r ,d1l-raw ,rr)))
           (declare (type u32 ,r))
           (setf (aref ,eg-arr ,i) (logand ,r #xFFFF)
                 (aref ,eg-state-arr ,i) (ash ,r -16))))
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
;;;     (:feedback (logand (ash (aref *opm-regs* (+ #x20 ch)) -3) 7) 8 *opm-fb0* *opm-fb1*)
;;;     (:phase *opm-phase* *opm-pinc* -6)
;;;     (:level (logand (opm-op #x60) #x7F) *opm-eg* 1000)
;;;     (:envelope *opm-eg-state* fm-step-op-eg AR D1R D2R D1L RR))
;;;
;;;   :algorithm FORM [LIST]    how the operators are connected: which row of *FM-ALGORITHMS*, or of a list like it with a row
;;;                             of any number of operators: two, one after the other, are (((0) (1)))
;;;   :feedback FORM BASE LAST BEFORE   operator 0 on itself: its last two outputs, added and shifted by FORM - BASE
;;;   :phase PHASE INC SHIFT    each operator's 20-bit phase and what it adds a step, an array or a form; a modulator's output
;;;                             goes in shifted
;;;   :level TL EG SILENT [TREMOLO]   TL, 7 bits of 0.75 dB, on the envelope of 10 bits, an array or a form, and TREMOLO
;;;                             added to them; from SILENT on it gives 0
;;;   :envelope STATE STEP RATE...    (STEP EG STATE OP RATE...) moves one envelope: FM-STEP-OP-EG by AR D1R D2R D1L RR. The
;;;                             array EG is :level's, or STATE is (EG STATE)
;;;   and what not every chip has:
;;;   :wave (EVAL ARG...) BITS  an operator is (EVAL PHASE LEVEL SILENT ARG...) by its phase's top BITS; else FM-SIN-EVAL, 8
;;;   :envelope-while COND      the channel's envelopes move in its own step while COND holds, after its phases
;;;   :gate COND                looked at after them: while COND does not hold the channel gives 0 and its feedback stands
;;;
;;; The forms read the registers of channel CH, operator SLOT. Made are (OPM-FM CH), a step of the channel and what it gives:
;;; a voice names it in a line :fm; (OPM-FM-ENVELOPES), a step of all envelopes, without :envelope-while; and
;;; (OPM-FM-OPERATOR CH SLOT MODULATION).
;;; The clauses are data: (FM-FACTS NAME WORD) gives them, in the names that (FM-FACTS NAME :INDEX) gives, to whoever plays
;;; the operators on a chip of its own.
(defmacro deffm (name (ch channels slot slots) &rest clauses)
  (let ((operator (intern (format nil "~A-OPERATOR" name))) (envelopes (intern (format nil "~A-ENVELOPES" name)))
        (op `(+ (* ,ch ,slots) ,slot)))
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
          (when (and (eq step 'fm-step-op-eg) (/= (length rates) 5))
            (error "DEFFM ~S: FM-STEP-OP-EG takes AR D1R D2R D1L RR, not ~S" name rates))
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
