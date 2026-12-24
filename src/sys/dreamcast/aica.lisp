;;;; aica.lisp - Dreamcast AICA sound processor (64 channels PCM/ADPCM, LPF, 128-step DSP, timers, RTC, ARM7DI, core:audio).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.dreamcast)

;;; ---------------------------------------------------------------------------
;;; 1. State arrays & registers
;;; ---------------------------------------------------------------------------

(declaim (type (simple-array u32 (2048)) *aica-ch-regs*))
(defparameter *aica-ch-regs* (make-array 2048 :element-type 'u32 :initial-element 0))

(declaim (type (simple-array u8 (64)) *aica-ch-active*))
(defparameter *aica-ch-active* (make-array 64 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u32 (64)) *aica-ch-step*))
(defparameter *aica-ch-step* (make-array 64 :element-type 'u32 :initial-element #x10000))

(declaim (type (simple-array u32 (64)) *aica-ch-phase*))
(defparameter *aica-ch-phase* (make-array 64 :element-type 'u32 :initial-element 0))

(declaim (type (simple-array s32 (64)) *aica-adpcm-last*))
(defparameter *aica-adpcm-last* (make-array 64 :element-type 's32 :initial-element 0))

(declaim (type (simple-array s32 (64)) *aica-adpcm-step*))
(defparameter *aica-adpcm-step* (make-array 64 :element-type 's32 :initial-element 127))

(declaim (type (simple-array u32 (64)) *aica-adpcm-pos*))
(defparameter *aica-adpcm-pos* (make-array 64 :element-type 'u32 :initial-element 0))

;;; ADPCM tables
(declaim (type (simple-array s32 (8)) *adpcm-qs* *adpcm-scale*))
(defparameter *adpcm-qs* (make-array 8 :element-type 's32 :initial-contents '(#x0E6 #x0E6 #x0E6 #x0E6 #x133 #x199 #x200 #x266)))
(defparameter *adpcm-scale* (make-array 8 :element-type 's32 :initial-contents '(1 3 5 7 9 11 13 15)))

;;; 3 dB step gain table (index 0 = mute, 1..15 = -42 dB .. 0 dB scaled to 256)
(declaim (type (simple-array s32 (16)) *aica-db-gain* *aica-pan-gain*))
(defparameter *aica-db-gain*
  (make-array 16 :element-type 's32 :initial-contents '(0 2 3 4 6 8 11 16 23 32 45 64 91 128 181 256)))
(defparameter *aica-pan-gain*
  (make-array 16 :element-type 's32 :initial-contents '(256 181 128 91 64 45 32 23 16 11 8 6 4 3 2 0)))

(declaim (type (simple-array u8 (64)) *aica-ch-lp* *aica-eg-state* *aica-feg-state*)
         (type (simple-array s32 (64)) *aica-eg-val* *aica-lpf-lp* *aica-lpf-bp* *aica-feg-val*))
(defparameter *aica-ch-lp* (make-array 64 :element-type 'u8 :initial-element 0))
(defparameter *aica-eg-state* (make-array 64 :element-type 'u8 :initial-element 3))
(defparameter *aica-eg-val* (make-array 64 :element-type 's32 :initial-element 1023))
(defparameter *aica-feg-state* (make-array 64 :element-type 'u8 :initial-element 0))
(defparameter *aica-feg-val* (make-array 64 :element-type 's32 :initial-element #x1FF8))
(defparameter *aica-lpf-lp* (make-array 64 :element-type 's32 :initial-element 0))
(defparameter *aica-lpf-bp* (make-array 64 :element-type 's32 :initial-element 0))

;;; AICA 128-step DSP state
(declaim (type (simple-array u32 (18)) *aica-ef-regs*)
         (type (simple-array s32 (128)) *aica-dsp-coef* *aica-dsp-temp*)
         (type (simple-array u32 (64)) *aica-dsp-madrs*)
         (type (simple-array u32 (512)) *aica-dsp-mpro*)
         (type (simple-array s32 (32)) *aica-dsp-mems*)
         (type (simple-array s32 (16)) *aica-dsp-mixs* *aica-dsp-efreg*)
         (type (simple-array s32 (2)) *aica-dsp-exts*)
         (type u32 *aica-rbp* *aica-rbl* *aica-dsp-mdec* *aica-dsp-active*))
(defparameter *aica-ef-regs* (make-array 18 :element-type 'u32 :initial-element 0))
(defparameter *aica-dsp-coef* (make-array 128 :element-type 's32 :initial-element 0))
(defparameter *aica-dsp-madrs* (make-array 64 :element-type 'u32 :initial-element 0))
(defparameter *aica-dsp-mpro* (make-array 512 :element-type 'u32 :initial-element 0))
(defparameter *aica-dsp-temp* (make-array 128 :element-type 's32 :initial-element 0))
(defparameter *aica-dsp-mems* (make-array 32 :element-type 's32 :initial-element 0))
(defparameter *aica-dsp-mixs* (make-array 16 :element-type 's32 :initial-element 0))
(defparameter *aica-dsp-efreg* (make-array 16 :element-type 's32 :initial-element 0))
(defparameter *aica-dsp-exts* (make-array 2 :element-type 's32 :initial-element 0))
(defparameter *aica-rbp* 0)
(defparameter *aica-rbl* 0)
(defparameter *aica-dsp-mdec* 0)
(defparameter *aica-dsp-active* 0)

;;; The registers, by words; a byte or a halfword is written beside the rest of its word. The common ones at 2800h are
;;; there only for an aligned access. What is no common register is a channel's or one of the DSP's memories.

(declaim (type u32 *aica-sample-ticks*))
(defparameter *aica-sample-ticks* 0)

;; one channel, CH
(defdevice aica-channel :size #x80 :order :le :lanes t :with ((ch u32)))
(defdevreg aica-channel play #x00 :place (aref *aica-ch-regs* (ash ch 5)) :keep #x7FFF
  :write ((when (logbitp 15 v) (aica-keyon-exec))))
(defdevreg aica-channel wave (#x04 :count 5) :place (aref *aica-ch-regs* (+ (ash ch 5) i 1)))
(defdevreg aica-channel pitch #x18 :place (aref *aica-ch-regs* (+ (ash ch 5) 6))
  :write ((setf (aref *aica-ch-step* ch) (aica-step-compute v))))
(defdevreg aica-channel mix (#x1C :count 25) :place (aref *aica-ch-regs* (+ (ash ch 5) i 7)))
(define-device-access aica-channel)

;; the 64 channels, and the DSP's memories: a word of 24 bits is two registers, its low byte and the rest
(defdevice aica-rows :size #x8000 :order :le :lanes t)
(defdevreg aica-rows channels (#x0000 :count 2048) :keep 0
  :read (aica-channel-read (ash i -5) (* 4 (logand i 31)))
  :write ((aica-channel-write (ash i -5) (* 4 (logand i 31)) written mask)))
(defdevreg aica-rows ef (#x2000 :count 18) :place (aref *aica-ef-regs* i) :keep #xFFFF)
(defdevreg aica-rows coef (#x3000 :count 128) :place (ldb (byte 16 0) (aref *aica-dsp-coef* i)) :keep #xFFF8
  :read (logand (aref *aica-dsp-coef* i) #xFFF8)
  :write ((setf (aref *aica-dsp-coef* i) (aica-dsp-s16 (aref *aica-dsp-coef* i)))))
(defdevreg aica-rows madrs (#x3200 :count 64) :place (aref *aica-dsp-madrs* i) :keep #xFFFF)
(defdevreg aica-rows mpro (#x3400 :count 512) :place (aref *aica-dsp-mpro* i) :keep #xFFFF
  :write ((aica-dsp-step-written old (logand v #xFFFF))))
(defdevreg aica-rows temp-lo (#x4000 :count 128 :stride 8) :place (ldb (byte 8 0) (aref *aica-dsp-temp* i))
  :write ((setf (aref *aica-dsp-temp* i) (aica-dsp-s24 (aref *aica-dsp-temp* i)))))
(defdevreg aica-rows temp-hi (#x4004 :count 128 :stride 8) :place (ldb (byte 16 8) (aref *aica-dsp-temp* i))
  :write ((setf (aref *aica-dsp-temp* i) (aica-dsp-s24 (aref *aica-dsp-temp* i)))))
(defdevreg aica-rows mems-lo (#x4400 :count 32 :stride 8) :place (ldb (byte 8 0) (aref *aica-dsp-mems* i))
  :write ((setf (aref *aica-dsp-mems* i) (aica-dsp-s24 (aref *aica-dsp-mems* i)))))
(defdevreg aica-rows mems-hi (#x4404 :count 32 :stride 8) :place (ldb (byte 16 8) (aref *aica-dsp-mems* i))
  :write ((setf (aref *aica-dsp-mems* i) (aica-dsp-s24 (aref *aica-dsp-mems* i)))))
(defdevreg aica-rows mixs-lo (#x4500 :count 16 :stride 8) :access :ro :read (ldb (byte 4 0) (aref *aica-dsp-mixs* i)))
(defdevreg aica-rows mixs-hi (#x4504 :count 16 :stride 8) :access :ro :read (ldb (byte 16 4) (aref *aica-dsp-mixs* i)))
(defdevreg aica-rows efreg (#x4580 :count 16) :place (ldb (byte 16 0) (aref *aica-dsp-efreg* i))
  :write ((setf (aref *aica-dsp-efreg* i) (aica-dsp-s16 (aref *aica-dsp-efreg* i)))))
(defdevreg aica-rows exts (#x45C0 :count 2) :access :ro :read (ldb (byte 16 0) (aref *aica-dsp-exts* i)))
(define-device-access aica-rows)

(defdevice aica :size #x8000 :order :le :lanes t :aligned t
  :rest (aica-rows-read off) :rest-write ((aica-rows-write off v mask)))
(defdevreg aica mvol #x2800 :var *aica-mvol* :reset 15 :keep 15)
(defdevreg aica ring #x2804 :keep 0 :read (aica-ring)
  :write ((aica-ring-set (logior (logandc2 (aica-ring) mask) written))))
(defdevreg aica mslc #x280C :var *aica-mslc* :keep #xFFFF)
;; the loop flag of the channel that MSLC names: a read clears it, and so does a narrow write, which reads the word
(defdevreg aica loop #x2810 :access :ro :read (aica-loop-flag) :read-acts t
  :write ((unless (= mask #xFFFFFFFF) (aica-loop-flag))))
(defdevreg aica position #x2814 :access :ro
  :read (ldb (byte 16 16) (aref *aica-ch-phase* (ldb (byte 6 8) *aica-mslc*))))
(defdevreg aica tima #x2890 :var *aica-tima* :keep #x7FF)
(defdevreg aica timb #x2894 :var *aica-timb* :keep #x7FF)
(defdevreg aica timc #x2898 :var *aica-timc* :keep #x7FF)
;; the interrupts to the ARM7 (SC) and to the SH-4 (MC): enabled, pending (either CPU sets bit 5), and a 1 clears
(defdevreg aica scieb #x289C :var *aica-scieb* :keep #x7FF :write ((aica-update-irqs)))
(defdevreg aica scipd #x28A0 :var *aica-scipd* :access :ro
  :write ((when (logbitp 5 written) (setq *aica-scipd* (logior *aica-scipd* 32)) (aica-update-irqs))))
(defdevreg aica scire #x28A4 :keep 0 :write ((setq *aica-scipd* (logandc2 *aica-scipd* written)) (aica-update-irqs)))
(defdevreg aica scilv0 #x28A8 :var *aica-scilv0* :keep #xFF :write ((aica-update-irqs)))
(defdevreg aica scilv1 #x28AC :var *aica-scilv1* :keep #xFF :write ((aica-update-irqs)))
(defdevreg aica scilv2 #x28B0 :var *aica-scilv2* :keep #xFF :write ((aica-update-irqs)))
(defdevreg aica mcieb #x28B4 :var *aica-mcieb* :keep #x7FF :write ((aica-update-irqs)))
(defdevreg aica mcipd #x28B8 :var *aica-mcipd* :access :ro
  :write ((when (logbitp 5 written) (setq *aica-mcipd* (logior *aica-mcipd* 32)) (aica-update-irqs))))
(defdevreg aica mcire #x28BC :keep 0 :write ((setq *aica-mcipd* (logandc2 *aica-mcipd* written)) (aica-update-irqs)))
(defdevreg aica arm-rst #x2C00 :var *aica-arm-rst* :reset 1 :keep 1
  :write ((when (and (= old 1) (evenp v)) (aica-arm-reset)) (setq *aica-armed* (logxor (logand v 1) 1))))
(defdevreg aica fiq-pend #x2D00 :var *aica-fiq-pend* :access :ro)
(defdevreg aica fiq-end #x2D04 :keep 0 :write ((setq *aica-fiq-pend* 0) (aica-update-irqs)))
(define-device-access aica :parts (aica-part-read aica-part-write))

;; the clock, which is set only while its last register lets it
(defdevice aica-rtc :size 16 :order :le :lanes t :aligned t)
(defdevreg aica-rtc hi 0 :var *aica-rtc-hi* :reset #x5000 :access :ro
  :write ((when (= *aica-rtc-en* 1) (setq *aica-rtc-hi* v))))
(defdevreg aica-rtc lo 4 :var *aica-rtc-lo* :access :ro
  :write ((when (= *aica-rtc-en* 1) (setq *aica-rtc-lo* v))))
(defdevreg aica-rtc en 8 :var *aica-rtc-en* :keep 1)
(define-device-access aica-rtc :parts (aica-rtc-part-read aica-rtc-part-write))

(declaim (notinline dc-disc-read-audio-sector))
(defun dc-disc-read-audio-sector (fad dst-ea)
  (declare (type u32 fad dst-ea) (ignore fad))
  (dotimes (i 2352) (mem-write 8 (+ dst-ea i) 0))
  0)

;;; GD-ROM CDDA streaming state (44.1 kHz stereo s16le mixed into AICA output)
(declaim (type u8 *cdda-playing*)
         (type u32 *cdda-fad* *cdda-start* *cdda-end* *cdda-repeat* *cdda-pos* *cdda-buf*))
(defparameter *cdda-playing* 0) ; 0=stopped, 1=playing, 2=paused, 3=completed
(defparameter *cdda-fad* 0)
(defparameter *cdda-start* 0)
(defparameter *cdda-end* 0)
(defparameter *cdda-repeat* 0)
(defparameter *cdda-pos* 588)
(defparameter *cdda-buf* 0)

;;; Audio resampler output state
(defvar *aica-rs* (make-aud-rs))
(declaim (type u8 *audio-on* *aica-out*))
(defparameter *audio-on* 1)
(defparameter *aica-out* 0)

;;; ---------------------------------------------------------------------------
;;; 2. Functions
;;; ---------------------------------------------------------------------------

(defun aica-update-irqs ()
  "Update ARM7DI FIQ level/line via SCILV0..2 and Holly SPU IRQ via MCIEB/MCIPD."
  (let ((pend (logand *aica-scieb* *aica-scipd*))
        (max-lvl 0))
    (declare (type u32 pend max-lvl))
    (when (/= pend 0)
      (dotimes (i 11)
        (when (logbitp i pend)
          (let* ((b (if (> i 7) 7 i))
                 (lvl (logior (ldb (byte 1 b) *aica-scilv0*)
                              (ash (ldb (byte 1 b) *aica-scilv1*) 1)
                              (ash (ldb (byte 1 b) *aica-scilv2*) 2))))
            (declare (type u32 b lvl))
            (when (> lvl max-lvl) (setq max-lvl lvl)))))
      ;; Fallback level 1 if enabled IRQ has zero SCILV programmed
      (when (= max-lvl 0) (setq max-lvl 1)))
    (when (and (= *aica-fiq-pend* 0) (> max-lvl 0))
      (setq *aica-fiq-pend* max-lvl))
    (setf (isa.a32::arm-fiq-line *aica-cpu*) (if (/= *aica-fiq-pend* 0) 1 0)))
  (if (/= (logand *aica-mcieb* *aica-mcipd*) 0)
      (holly-raise-ext +ist-ext-spu+)
      (holly-clear-ext +ist-ext-spu+))
  nil)

(defun aica-arm-reset ()
  "Reset ARM7DI CPU registers to power-on state."
  (dotimes (i 16)
    (setf (aref (isa.a32::arm-r *aica-cpu*) i) 0))
  (dotimes (i 22)
    (setf (aref (isa.a32::arm-bank *aica-cpu*) i) 0))
  (dotimes (i 6)
    (setf (aref (isa.a32::arm-spsr *aica-cpu*) i) 0))
  (isa.a32::arm-reset *aica-cpu*)
  (setf (isa.a32::arm-pc *aica-cpu*) 0
        (isa.a32::arm-npc *aica-cpu*) 0)
  nil)

(defun aica-reset ()
  "Full AICA reset: clear all state, reset ARM7DI, schedule first sample event."
  (dotimes (i 2048)
    (setf (aref *aica-ch-regs* i) 0))
  (dotimes (i 64)
    (setf (aref *aica-ch-active* i) 0)
    (setf (aref *aica-ch-lp* i) 0)
    (setf (aref *aica-eg-state* i) 3)
    (setf (aref *aica-eg-val* i) 1023)
    (setf (aref *aica-feg-state* i) 0)
    (setf (aref *aica-feg-val* i) #x1FF8)
    (setf (aref *aica-lpf-lp* i) 0)
    (setf (aref *aica-lpf-bp* i) 0)
    (setf (aref *aica-ch-step* i) #x10000)
    (setf (aref *aica-ch-phase* i) 0)
    (setf (aref *aica-adpcm-last* i) 0)
    (setf (aref *aica-adpcm-step* i) 127)
    (setf (aref *aica-adpcm-pos* i) 0))
  (dotimes (i 18) (setf (aref *aica-ef-regs* i) 0))
  (dotimes (i 128) (setf (aref *aica-dsp-coef* i) 0 (aref *aica-dsp-temp* i) 0))
  (dotimes (i 64) (setf (aref *aica-dsp-madrs* i) 0))
  (dotimes (i 512) (setf (aref *aica-dsp-mpro* i) 0))
  (dotimes (i 32) (setf (aref *aica-dsp-mems* i) 0))
  (dotimes (i 16) (setf (aref *aica-dsp-mixs* i) 0 (aref *aica-dsp-efreg* i) 0))
  (setf (aref *aica-dsp-exts* 0) 0 (aref *aica-dsp-exts* 1) 0
        *aica-rbp* 0 *aica-rbl* 0 *aica-dsp-mdec* 0 *aica-dsp-active* 0)
  (aica-registers-reset)
  (aica-rtc-registers-reset)
  (setf *aica-armed* 0
        *aica-sample-ticks* 0
        *aica-samples* 0
        *aica-last-l* 0
        *aica-last-r* 0
        *aica-out* 0
        *cdda-playing* 0
        *cdda-fad* 0
        *cdda-start* 0
        *cdda-end* 0
        *cdda-repeat* 0
        *cdda-pos* 588)
  (aica-arm-reset)
  (sched-in +ev-aica+ +aica-sample-cycles+)
  nil)

(defun aica-step-compute (pitch-reg)
  "Compute the 16.16 fixed-point phase step from a pitch register value."
  (declare (type u32 pitch-reg))
  (let* ((o (ldb (byte 4 11) pitch-reg))
         (oct (if (>= o 8) (- o 16) o))
         (fns (ldb (byte 10 0) pitch-reg))
         (base (+ #x10000 (ash fns 6))))
    (let ((step (if (>= oct 0)
                    (wrap 32 (ash base oct))
                    (ash base (- oct)))))
      (if (< step 1) 1 step))))

(defun aica-keyon-exec ()
  "Process key-on/key-off for all 64 channels with ADSR envelope attack/release transitions."
  (dotimes (ch 64)
    (let* ((base (ash ch 5))
           (w0 (aref *aica-ch-regs* base))
           (kyonb (ldb (byte 1 14) w0))
           (ar (logand (aref *aica-ch-regs* (+ base 4)) #x1F)))
      (declare (type u32 base w0 ar) (type u8 kyonb))
      (if (= kyonb 1)
          (when (or (= (aref *aica-ch-active* ch) 0) (= (aref *aica-eg-state* ch) 3))
            (setf (aref *aica-ch-active* ch) 1
                  (aref *aica-ch-lp* ch) 0
                  (aref *aica-ch-phase* ch) 0
                  (aref *aica-adpcm-last* ch) 0
                  (aref *aica-adpcm-step* ch) 127
                  (aref *aica-adpcm-pos* ch) 0
                  (aref *aica-eg-state* ch) (if (or (= ar 0) (>= ar 31)) 1 0)
                  (aref *aica-eg-val* ch) (if (or (= ar 0) (>= ar 31)) 0 1023)
                  (aref *aica-feg-state* ch) 0
                  (aref *aica-feg-val* ch) (logand (aref *aica-ch-regs* (+ base 11)) #x1FFF)
                  (aref *aica-lpf-lp* ch) 0
                  (aref *aica-lpf-bp* ch) 0))
          (when (/= (aref *aica-ch-active* ch) 0)
            (setf (aref *aica-eg-state* ch) 3
                  (aref *aica-feg-state* ch) 3)))))
  nil)

;; what a channel's registers say
(defmacro aica-chreg (ch n) `(aref *aica-ch-regs* (+ (ash ,ch 5) ,n)))
(defun aica-pcms (ch) (declare (type u32 ch)) (ldb (byte 2 7) (aica-chreg ch 0)))
(defun aica-lpctl (ch) (declare (type u32 ch)) (ldb (byte 1 9) (aica-chreg ch 0)))
(defun aica-lsa (ch) (declare (type u32 ch)) (logand (aica-chreg ch 2) #xFFFF))
(defun aica-lea (ch) (declare (type u32 ch)) (logand (aica-chreg ch 3) #xFFFF))
(defun aica-isel (ch) (declare (type u32 ch)) (logand (aica-chreg ch 8) #xF))
(defun aica-imxl (ch) (declare (type u32 ch)) (ldb (byte 4 4) (aica-chreg ch 8)))

(defun aica-fetch-sample (ch)
  "the sample of channel CH at its phase, 0 once it has ended: 16 or 8 bits, or 4-bit ADPCM decoded up to it"
  (declare (type u32 ch))
  (let ((sa (logand (logior (ash (logand (aica-chreg ch 0) #x7F) 16) (logand (aica-chreg ch 1) #xFFFF)) #x001FFFFF))
        (pcms (aica-pcms ch))
        (sidx (ash (aref *aica-ch-phase* ch) -16))
        (sample 0))
    (declare (type u32 sa pcms sidx) (type s32 sample))
    (when (/= (aref *aica-ch-active* ch) 0)
      (setq sample
            (cond
              ((= pcms 0)
               (let* ((addr (+ sa (* 2 sidx)))
                      (v (mem-read 16 (+ +aica-ram+ (logand addr #x001FFFFE)) :le)))
                 (declare (type u32 addr) (type u16 v))
                 (if (>= v #x8000) (- (the s32 v) #x10000) (the s32 v))))
              ((= pcms 1)
               (let* ((addr (+ sa sidx))
                      (v (mem-read 8 (+ +aica-ram+ (logand addr #x001FFFFF)))))
                 (declare (type u32 addr) (type u8 v))
                 (ash (if (>= v 128) (- (the s32 v) 256) (the s32 v)) 8)))
              (t
               ;; Yamaha AICA 4-bit ADPCM: low nibble first (even pos), high nibble second (odd pos)
               (let ((pos (aref *aica-adpcm-pos* ch))
                     (last (aref *aica-adpcm-last* ch))
                     (step (aref *aica-adpcm-step* ch)))
                 (declare (type u32 pos) (type s32 last step))
                 (loop
                   (when (> pos sidx) (return last))
                   (let* ((byte-addr (+ sa (ash pos -1)))
                          (b (mem-read 8 (+ +aica-ram+ (logand byte-addr #x001FFFFF))))
                          (nibble (if (= (logand pos 1) 0) (logand b #xF) (ash b -4)))
                          (scale-val (aref *adpcm-scale* (logand nibble 7)))
                          (qs-val (aref *adpcm-qs* (logand nibble 7)))
                          (delta (ash (* step scale-val) -3))
                          (new-last (if (>= nibble 8) (- last delta) (+ last delta)))
                          (clamped (min 32767 (max -32768 new-last)))
                          (new-step (min 24576 (max 127 (ash (* step qs-val) -8)))))
                     (declare (type u32 byte-addr) (type u8 b nibble)
                              (type s32 scale-val qs-val delta new-last clamped new-step))
                     (setq last clamped step new-step pos (+ pos 1))))
                 (setf (aref *aica-adpcm-pos* ch) pos
                       (aref *aica-adpcm-last* ch) last
                       (aref *aica-adpcm-step* ch) step)
                 last)))))
    sample))

(defun aica-tick-timers ()
  "Advance AICA Timers A/B/C and sample IRQ on each 44.1 kHz sample."
  (setq *aica-sample-ticks* (wrap 32 (+ *aica-sample-ticks* 1)))
  (let ((ticks *aica-sample-ticks*)
        (irq 0))
    (declare (type u32 ticks irq))
    (let ((ctl (ldb (byte 3 8) *aica-tima*)))
      (declare (type u32 ctl))
      (when (= (logand ticks (- (ash 1 ctl) 1)) 0)
        (let ((c (logand (+ (logand *aica-tima* #xFF) 1) #xFF)))
          (declare (type u32 c))
          (setq *aica-tima* (logior (logand *aica-tima* #x700) c))
          (when (= c 0) (setq irq (logior irq (ash 1 6)))))))
    (let ((ctl (ldb (byte 3 8) *aica-timb*)))
      (declare (type u32 ctl))
      (when (= (logand ticks (- (ash 1 ctl) 1)) 0)
        (let ((c (logand (+ (logand *aica-timb* #xFF) 1) #xFF)))
          (declare (type u32 c))
          (setq *aica-timb* (logior (logand *aica-timb* #x700) c))
          (when (= c 0) (setq irq (logior irq (ash 1 7)))))))
    (let ((ctl (ldb (byte 3 8) *aica-timc*)))
      (declare (type u32 ctl))
      (when (= (logand ticks (- (ash 1 ctl) 1)) 0)
        (let ((c (logand (+ (logand *aica-timc* #xFF) 1) #xFF)))
          (declare (type u32 c))
          (setq *aica-timc* (logior (logand *aica-timc* #x700) c))
          (when (= c 0) (setq irq (logior irq (ash 1 8)))))))
    ;; Bit 10: 1-sample interrupt (44.1 kHz)
    (setq irq (logior irq (ash 1 10)))
    (setq *aica-scipd* (logior *aica-scipd* irq)
          *aica-mcipd* (logior *aica-mcipd* irq))
    (aica-update-irqs))
  nil)

(defun aica-tl-gain (tl)
  "Approximate 0.375 dB/step Total Level attenuation (0..255) -> 0..256 linear gain."
  (declare (type u32 tl))
  (if (>= tl 240)
      0
      (let* ((oct (ash tl -4))
             (frac (logand tl 15))
             (hi (ash 256 (- oct)))
             (lo (ash hi -1)))
        (declare (type u32 oct frac) (type s32 hi lo))
        (- hi (ash (* (- hi lo) (the s32 frac)) -4)))))

;; both envelopes count a rate 0..31 alike: the samples between two steps, and the size of a step from rate 20 on
(defun aica-rate-mask (rate)
  (declare (type u32 rate))
  (- (ash 1 (if (>= rate 20) 0 (min 12 (- 20 rate)))) 1))
(defun aica-rate-step (rate from slow)
  (declare (type u32 rate from) (type s32 slow))
  (if (>= rate 20) (ash 1 (- (min rate 28) from)) slow))

;; the filter's cutoff, FLV0..FLV4 by FAR, FD1R, FD2R and FRR: a step towards the state's level, the next state there
(defvoice aica-feg ()
  (:let (st u8 (aref *aica-feg-state* ch)))
  (:let (tgt s32 (logand (aica-chreg ch (+ 12 (min 3 st))) #x1FFF))
        (rate u32 (case st
                    (0 (ldb (byte 5 8) (aica-chreg ch 16)))
                    (1 (logand (aica-chreg ch 16) #x1F))
                    (2 (ldb (byte 5 8) (aica-chreg ch 17)))
                    (t (logand (aica-chreg ch 17) #x1F)))))
  (:while (> rate 0))
  (:while (= (logand *aica-sample-ticks* (aica-rate-mask rate)) 0))
  (:let (val s32 (aref *aica-feg-val* ch))
        (step s32 (aica-rate-step rate 18 4)))
  (:branch (:while (< val tgt))
           (:set (aref *aica-feg-val* ch) (min tgt (+ val step)))
           (:while (and (= (aref *aica-feg-val* ch) tgt) (< st 2)))
           (:set (aref *aica-feg-state* ch) (+ st 1)))
  (:branch (:while (> val tgt))
           (:set (aref *aica-feg-val* ch) (max tgt (- val step)))
           (:while (and (= (aref *aica-feg-val* ch) tgt) (< st 2)))
           (:set (aref *aica-feg-state* ch) (+ st 1)))
  (:branch (:while (and (= val tgt) (< st 2)))
           (:set (aref *aica-feg-state* ch) (+ st 1))))

(defvoices aica-filter-envelope (aica-feg) :args ((ch u32)))

;;; BY HAND (#4131): a resonant filter has no line in DEFVOICE. Wanted: a clause for it (src/core/soundchip.lisp).
(defun aica-lpf-apply (ch sample)
  "Apply per-channel 2-pole resonant state-variable LPF (Q, LPOFF, FLV0..4) to SAMPLE."
  (declare (type u32 ch) (type s32 sample))
  (let* ((base (ash ch 5))
         (r10 (aref *aica-ch-regs* (+ base 10)))
         (lpoff (ldb (byte 1 5) r10))
         (q (logand r10 #x1F))
         (f0 (logand (aref *aica-ch-regs* (+ base 11)) #x1FFF))
         (f1 (logand (aref *aica-ch-regs* (+ base 12)) #x1FFF))
         (f2 (logand (aref *aica-ch-regs* (+ base 13)) #x1FFF))
         (f3 (logand (aref *aica-ch-regs* (+ base 14)) #x1FFF))
         (f4 (logand (aref *aica-ch-regs* (+ base 15)) #x1FFF)))
    (declare (type u32 base r10 q f0 f1 f2 f3 f4) (type u8 lpoff))
    (when (or (= lpoff 1) (and (= f0 0) (= f1 0) (= f2 0) (= f3 0) (= f4 0) (= q 0)))
      (return-from aica-lpf-apply sample))
    (aica-filter-envelope ch)
    (let ((fv (aref *aica-feg-val* ch)))
      (declare (type s32 fv))
      (when (and (>= fv #x1FF0) (= q 0))
        (return-from aica-lpf-apply sample))
      (let* ((oct (ash (max 0 fv) -9))
             (mant (logior #x200 (logand (max 0 fv) #x1FF)))
             (sh (- oct 11))
             (f (min 3072 (max 8 (ash mant sh))))
             (qd (- 4096 (* (the s32 q) 104)))
             (lp0 (aref *aica-lpf-lp* ch))
             (bp0 (aref *aica-lpf-bp* ch))
             (lp (min 32767 (max -32768 (+ lp0 (ash (* f bp0) -12)))))
             (hp (min 32767 (max -32768 (- (- sample lp) (ash (* qd bp0) -12)))))
             (bp (min 32767 (max -32768 (+ bp0 (ash (* f hp) -12))))))
        (declare (type s32 oct mant sh f qd lp0 bp0 lp hp bp))
        (setf (aref *aica-lpf-lp* ch) lp
              (aref *aica-lpf-bp* ch) bp)
        lp))))

(defun aica-dsp-pack16 (val)
  "Compress 24-bit signed fixed-point DSP value to AICA 16-bit floating-point format."
  (declare (type s32 val))
  (let* ((sign (if (< val 0) 1 0))
         (v (if (< val 0) (- (min #x7FFFFF (- val))) (min #x7FFFFF val)))
         (mag (if (< v 0) (logxor v -1) v))
         (exp 0))
    (declare (type u32 sign exp) (type s32 v mag))
    (loop while (and (< exp 3) (= (logand mag #x400000) 0)) do
      (setq mag (ash mag 1) exp (+ exp 1)))
    (let* ((sh (- 11 exp))
           (mant (logand (ash v (- sh)) #xFFF)))
      (declare (type s32 sh) (type u32 mant))
      (wrap 16 (logior (ash sign 15) (ash exp 11) (logand mant #x7FF))))))

(defun aica-dsp-unpack16 (raw)
  "Expand AICA 16-bit floating-point value to 24-bit signed fixed-point."
  (declare (type u16 raw))
  (let* ((sign (ldb (byte 1 15) raw))
         (exp (ldb (byte 4 11) raw))
         (mant (logand raw #x7FF))
         (e (min 3 exp))
         (v (if (= sign 1)
                (logior #xFFF00000 (ash (logior #x800 mant) (- 11 e)))
                (ash mant (- 11 e)))))
    (declare (type u32 sign exp mant e) (type s32 v))
    (if (/= (logand v #x800000) 0) (logior v #xFF000000) (logand v #x7FFFFF))))

(defun aica-dsp-s16 (v)
  "Sign-extend low 16 bits of V to s32."
  (declare (type s32 v))
  (if (/= (logand v #x8000) 0) (- (logand v #xFFFF) #x10000) (logand v #xFFFF)))

(defun aica-dsp-s24 (v)
  "Sign-extend low 24 bits of V to s32."
  (declare (type s32 v))
  (if (/= (logand v #x800000) 0) (logior v #xFF000000) (logand v #x7FFFFF)))

(defun aica-dsp-step ()
  "Execute one 128-step AICA VLIW DSP sample cycle (TEMP, MEMS, MIXS, COEF, MADRS, EFREG)."
  (let ((acc 0) (shifted 0) (yreg 0) (frc-reg 0) (adrs-reg 0)
        (rbl-mask (case *aica-rbl* (0 #x1FFF) (1 #x3FFF) (2 #x7FFF) (t #xFFFF)))
        (rbp-base (ash *aica-rbp* 11))
        (mdec *aica-dsp-mdec*))
    (declare (type s32 acc shifted yreg frc-reg adrs-reg) (type u32 rbl-mask rbp-base mdec))
    (dotimes (step 128)
      (let* ((mi (ash step 2))
             (w0 (aref *aica-dsp-mpro* mi))
             (w1 (aref *aica-dsp-mpro* (+ mi 1)))
             (w2 (aref *aica-dsp-mpro* (+ mi 2)))
             (w3 (aref *aica-dsp-mpro* (+ mi 3))))
        (declare (type u32 mi w0 w1 w2 w3))
        (when (/= (logior w0 w1 w2 w3) 0)
          (let* ((tra (ldb (byte 7 9) w0))
                 (twt (ldb (byte 1 8) w0))
                 (twa (ldb (byte 7 1) w0))
                 (xsel (ldb (byte 1 15) w1))
                 (ysel (ldb (byte 2 13) w1))
                 (ira (ldb (byte 6 7) w1))
                 (iwt (ldb (byte 1 6) w1))
                 (iwa (ldb (byte 5 1) w1))
                 (tbl (ldb (byte 1 15) w2))
                 (mwt (ldb (byte 1 14) w2))
                 (mrd (ldb (byte 1 13) w2))
                 (ewt (ldb (byte 1 12) w2))
                 (ewa (ldb (byte 4 8) w2))
                 (adrl (ldb (byte 1 7) w2))
                 (frcl (ldb (byte 1 6) w2))
                 (shft (ldb (byte 2 4) w2))
                 (yrl (ldb (byte 1 3) w2))
                 (negb (ldb (byte 1 2) w2))
                 (zero (ldb (byte 1 1) w2))
                 (bsel (logand w2 1))
                 (nofl (ldb (byte 1 15) w3))
                 (coef-idx (ldb (byte 7 8) w3))
                 (masa (ldb (byte 6 2) w3))
                 (adreb (ldb (byte 1 1) w3))
                 (nxadr (logand w3 1))
                 (inputs (cond ((< ira 32) (aref *aica-dsp-mems* ira))
                               ((< ira 48) (ash (aref *aica-dsp-mixs* (- ira 32)) 4))
                               ((< ira 50) (ash (aref *aica-dsp-exts* (- ira 48)) 8))
                               (t 0)))
                 (temp-val (aref *aica-dsp-temp* (logand (+ tra mdec) #x7F)))
                 (x (if (= xsel 1) inputs temp-val))
                 (y (case ysel
                      (0 frc-reg)
                      (1 (ash (aref *aica-dsp-coef* coef-idx) -3))
                      (2 (logand (ash yreg -11) #x1FFF))
                      (t (logand (ash yreg -4) #xFFF))))
                 (ys (if (/= (logand y #x1000) 0) (logior y #xFFFFE000) (logand y #x1FFF)))
                 (b (cond ((= zero 1) 0)
                          ((= bsel 1) shifted)
                          (t temp-val)))
                 (bs (if (= negb 1) (- b) b)))
            (declare (type u32 tra twa ira iwa ewa coef-idx masa)
                     (type u8 twt xsel ysel iwt tbl mwt mrd ewt adrl frcl shft yrl negb zero bsel nofl adreb nxadr)
                     (type s32 inputs temp-val x y ys b bs))
            (when (= yrl 1) (setq yreg inputs))
            (when (= frcl 1)
              (setq frc-reg (if (= shft 3) (logand (ash shifted -11) #xFFF) (logand (ash shifted -11) #x1FFF))))
            (when (= adrl 1)
              (setq adrs-reg (if (= shft 3) (logand (ash shifted -12) #xFFF) (logand (ash inputs -16) #xFFF))))
            ;; 24x13 MAC: (x * ys) >> 12 + bs
            (let* ((prod (the s64 (* (the s64 x) (the s64 ys))))
                   (mac (+ (the s32 (ash prod -12)) bs)))
              (declare (type s64 prod) (type s32 mac))
              (setq acc mac)
              (setq shifted
                    (case shft
                      (0 (min #x7FFFFF (max -8388608 acc)))
                      (1 (min #x7FFFFF (max -8388608 (ash acc 1))))
                      (2 (aica-dsp-s24 (ash acc 1)))
                      (t (aica-dsp-s24 acc)))))
            (when (= twt 1)
              (setf (aref *aica-dsp-temp* (logand (+ twa mdec) #x7F)) shifted))
            (when (= ewt 1)
              (setf (aref *aica-dsp-efreg* ewa) (min 32767 (max -32768 (ash shifted -8)))))
            (when (or (= mrd 1) (= mwt 1))
              (let* ((off (+ (aref *aica-dsp-madrs* masa)
                             (if (= adreb 1) (the u32 (logand adrs-reg #xFFFF)) 0)
                             nxadr))
                     (idx (if (= tbl 1) (logand off #xFFFF) (logand (+ off mdec) rbl-mask)))
                     (addr (logand (+ rbp-base (ash idx 1)) #x001FFFFE)))
                (declare (type u32 off idx addr))
                (when (= mwt 1)
                  (let ((wval (if (= nofl 1) (wrap 16 (ash shifted -8)) (aica-dsp-pack16 shifted))))
                    (declare (type u16 wval))
                    (mem-write 16 (+ +aica-ram+ addr) wval :le)))
                (when (and (= mrd 1) (= iwt 1))
                  (let* ((raw (mem-read 16 (+ +aica-ram+ addr) :le))
                         (val (if (= nofl 1)
                                  (aica-dsp-s24 (ash (if (>= raw #x8000) (- (the s32 raw) #x10000) (the s32 raw)) 8))
                                  (aica-dsp-unpack16 raw))))
                    (declare (type u16 raw) (type s32 val))
                    (setf (aref *aica-dsp-mems* iwa) val)))))))))
    (setq *aica-dsp-mdec* (logand (- mdec 1) #xFFFF)))
  nil)

;;; ---------------------------------------------------------------------------
;;; The voices: the 64 channels, the disc's audio, the DSP and its 16 returns
;;; ---------------------------------------------------------------------------

(declaim (type s32 *aica-wave* *aica-cd-l* *aica-cd-r* *aica-suml* *aica-sumr*))
(defparameter *aica-wave* 0)                    ; the sample of the channel at its clock, filtered
(defparameter *aica-cd-l* 0)
(defparameter *aica-cd-r* 0)
(defparameter *aica-suml* 0)
(defparameter *aica-sumr* 0)

;; a level G under PAN: bit 4 says which side is turned down, bits 0-3 by how much
(defun aica-pan-left (g pan)
  (declare (type s32 g) (type u32 pan))
  (if (logbitp 4 pan) (ash (* g (aref *aica-pan-gain* (logand pan 15))) -8) g))
(defun aica-pan-right (g pan)
  (declare (type s32 g) (type u32 pan))
  (if (logbitp 4 pan) g (ash (* g (aref *aica-pan-gain* (logand pan 15))) -8)))

(defun aica-tg (ch)
  "the gain of CH's total level and of its envelope"
  (declare (type u32 ch))
  (aica-tl-gain (min 255 (+ (ldb (byte 8 8) (aica-chreg ch 10)) (ash (the u32 (aref *aica-eg-val* ch)) -2)))))

(defun aica-dry-gain (ch)
  "CH's gain to the output: DISDL, or IMXL while the DSP stands still"
  (declare (type u32 ch))
  (let* ((disdl (ldb (byte 4 8) (aica-chreg ch 9)))
         (lvl (if (/= disdl 0) disdl (if (= *aica-dsp-active* 0) (aica-imxl ch) 0))))
    (declare (type u32 disdl lvl))
    (ash (* (aref *aica-db-gain* lvl) (aica-tg ch)) -8)))

(defun aica-cdda-next ()
  "the disc's next frame into *AICA-CD-L* and -R and the DSP's inputs, 0 where none plays"
  (setq *aica-cd-l* 0 *aica-cd-r* 0)
  (when (= *cdda-playing* 1)
    (when (= *cdda-buf* 0) (setq *cdda-buf* (stage-alloc 2352)))
    (when (>= *cdda-pos* 588)
      (if (>= *cdda-fad* *cdda-end*)
          (if (> *cdda-repeat* 0)
              (progn
                (when (< *cdda-repeat* 15) (setq *cdda-repeat* (- *cdda-repeat* 1)))
                (setq *cdda-fad* *cdda-start* *cdda-pos* 0)
                (dc-disc-read-audio-sector *cdda-fad* *cdda-buf*))
              (setq *cdda-playing* 3))
          (progn
            (dc-disc-read-audio-sector *cdda-fad* *cdda-buf*)
            (setq *cdda-fad* (+ *cdda-fad* 1) *cdda-pos* 0))))
    (when (and (= *cdda-playing* 1) (< *cdda-pos* 588))
      (let* ((off (* *cdda-pos* 4))
             (ul (mem-read 16 (+ *cdda-buf* off) :le))
             (ur (mem-read 16 (+ *cdda-buf* off 2) :le))
             (sl (if (>= ul #x8000) (- (the s32 ul) #x10000) (the s32 ul)))
             (sr (if (>= ur #x8000) (- (the s32 ur) #x10000) (the s32 ur))))
        (declare (type u32 off) (type u16 ul ur) (type s32 sl sr))
        (setf (aref *aica-dsp-exts* 0) sl (aref *aica-dsp-exts* 1) sr)
        (setq *aica-cd-l* sl *aica-cd-r* sr *cdda-pos* (+ *cdda-pos* 1)))))
  *aica-cd-l*)

(defvoice aica-slot (ch 64)
  (:while (/= (aref *aica-ch-active* ch) 0) :silent)
  ;; the amplitude's envelope, 0 loudest .. 1023: attack, decay to DL, decay 2 and release by AR, D1R, D2R and RR
  (:branch (:let (st u8 (aref *aica-eg-state* ch)))
           (:let (rate u32 (case st
                             (0 (logand (aica-chreg ch 4) #x1F))
                             (1 (ldb (byte 5 6) (aica-chreg ch 4)))
                             (2 (ldb (byte 5 11) (aica-chreg ch 4)))
                             (t (logand (aica-chreg ch 5) #x1F)))))
           (:branch (:while (and (= st 3) (= rate 0)))
                    (:set (aref *aica-ch-active* ch) 0))
           (:while (> rate 0))
           (:while (= (logand *aica-sample-ticks* (aica-rate-mask rate)) 0))
           (:let (val s32 (aref *aica-eg-val* ch))
                 (step s32 (aica-rate-step rate 20 1)))
           (:branch (:while (= st 0))
                    (:set (aref *aica-eg-val* ch) (max 0 (- val (* step 4))))
                    (:while (= (aref *aica-eg-val* ch) 0))
                    (:set (aref *aica-eg-state* ch) 1))
           (:branch (:while (= st 1))
                    (:set (aref *aica-eg-val* ch) (min 1023 (+ val step)))
                    (:while (>= (aref *aica-eg-val* ch) (ash (ldb (byte 5 5) (aica-chreg ch 5)) 5)))
                    (:set (aref *aica-eg-state* ch) 2))
           (:branch (:while (= st 2))
                    (:set (aref *aica-eg-val* ch) (min 1023 (+ val step))))
           (:branch (:while (> st 2))
                    (:set (aref *aica-eg-val* ch) (min 1023 (+ val (* step 2))))
                    (:while (>= (aref *aica-eg-val* ch) 1023))
                    (:set (aref *aica-ch-active* ch) 0)))
  ;; the loop: at LEA the channel goes back to LSA (LPCTL), else it ends
  (:branch (:while (and (> (aica-lea ch) 0) (>= (ash (aref *aica-ch-phase* ch) -16) (aica-lea ch))))
           (:set (aref *aica-ch-lp* ch) 1)
           (:branch (:while (= (aica-lpctl ch) 1))
                    (:branch (:while (/= (aref *aica-ch-active* ch) 0))    ; an ended channel keeps its play position
                             (:set (aref *aica-ch-phase* ch) (ash (aica-lsa ch) 16)))
                    (:while (or (= (aica-pcms ch) 2) (= (aica-lsa ch) 0)))
                    (:set (aref *aica-adpcm-pos* ch) 0)
                    (:set (aref *aica-adpcm-last* ch) 0)
                    (:set (aref *aica-adpcm-step* ch) 127))
           (:while (/= (aica-lpctl ch) 1))
           (:set (aref *aica-ch-active* ch) 0))
  (:sample *aica-wave* (setq *aica-wave* (aica-lpf-apply ch (aica-fetch-sample ch))))
  (:branch (:while (/= (aref *aica-ch-active* ch) 0))
           (:add (aref *aica-ch-phase* ch) (aref *aica-ch-step* ch) 32))
  ;; the send to the DSP
  (:branch (:while (> *aica-dsp-active* 0))
           (:while (/= (aica-imxl ch) 0))
           (:set (aref *aica-dsp-mixs* (aica-isel ch))
                 (min #x7FFFF (max -524288 (+ (aref *aica-dsp-mixs* (aica-isel ch))
                                              (ash (* *aica-wave* (ash (* (aref *aica-db-gain* (aica-imxl ch)) (aica-tg ch)) -8))
                                                   -4))))))
  (:wave *aica-wave*
         (aica-pan-left (aica-dry-gain ch) (ldb (byte 5 0) (aica-chreg ch 9)))
         (aica-pan-right (aica-dry-gain ch) (ldb (byte 5 0) (aica-chreg ch 9)))
         :shift -8))

(defvoice aica-cdda ()
  (:sample *aica-cd-l* (aica-cdda-next))
  (:level *aica-cd-l* *aica-cd-r*))

(defvoice aica-effects ()
  (:while (> *aica-dsp-active* 0))
  (:do (aica-dsp-step)))

(defvoice aica-return (i 16)                    ; what the DSP gives back: EFSDL and EFPAN
  (:while (and (> *aica-dsp-active* 0) (/= (ldb (byte 4 8) (aref *aica-ef-regs* i)) 0)) :silent)
  (:wave (aref *aica-dsp-efreg* i)
         (aica-pan-left (aref *aica-db-gain* (ldb (byte 4 8) (aref *aica-ef-regs* i))) (logand (aref *aica-ef-regs* i) #x1F))
         (aica-pan-right (aref *aica-db-gain* (ldb (byte 4 8) (aref *aica-ef-regs* i))) (logand (aref *aica-ef-regs* i) #x1F))
         :shift -8))

(defsoundchip aica :divider 1 :step (aica-voices-step) :out ((aica-mix-left) (aica-mix-right))
  :voices (aica-slot aica-cdda aica-effects aica-return) :latch (*aica-suml* *aica-sumr*))

(defun aica-sample-event ()
  "Main AICA sample event: tick timers, step ARM7DI, a clock of the voices, the master volume, push core:audio."
  (aica-tick-timers)
  (when (= *aica-arm-rst* 0)
    (dotimes (k 64)
      (isa.a32::arm-step *aica-cpu*)))
  (when (> *aica-dsp-active* 0)
    (dotimes (i 16) (setf (aref *aica-dsp-mixs* i) 0)))
  (let ((mvol (aref *aica-db-gain* (logand *aica-mvol* 15))))
    (declare (type s32 mvol))
    (aica-voices-step)
    (setq *aica-last-l* (min 32767 (max -32768 (ash (* (aica-mix-left) mvol) -8)))
          *aica-last-r* (min 32767 (max -32768 (ash (* (aica-mix-right) mvol) -8)))
          *aica-samples* (+ *aica-samples* 1)))
  (when (= *aica-out* 0)
    (setq *aica-out* (if (and (= *audio-on* 1) (= (aout-start 44100) 1)) 1 2))
    (when (= *aica-out* 1) (aud-rs-set *aica-rs* 44100 (aout-rate) (aout-rule 0))))
  (when (= *aica-out* 1)
    (aud-rs-feed (*aica-rs* *aica-last-l* *aica-last-r* ol or)
      (aout-frame ol or)))
  (sched-in +ev-aica+ +aica-sample-cycles+)
  nil)

(defun aica-ring ()
  "the DSP's ring buffer: its place and its length"
  (logior *aica-rbp* (ash *aica-rbl* 13)))

(defun aica-ring-set (v)
  (declare (type u32 v))
  (setq *aica-rbp* (logand v #xFFF) *aica-rbl* (ldb (byte 2 13) v))
  nil)

(defun aica-loop-flag ()
  "bit 15: the channel that MSLC names has passed its loop's end since the last time this was asked"
  (let* ((ch (ldb (byte 6 8) *aica-mslc*)) (lp (aref *aica-ch-lp* ch)))
    (declare (type u32 ch) (type u8 lp))
    (setf (aref *aica-ch-lp* ch) 0)
    (ash (the u32 lp) 15)))

(defun aica-dsp-step-written (old new)
  "the DSP runs while a step of its program is not 0: they are counted"
  (declare (type u32 old new))
  (when (and (= old 0) (/= new 0)) (setq *aica-dsp-active* (+ *aica-dsp-active* 1)))
  (when (and (/= old 0) (= new 0) (> *aica-dsp-active* 0)) (setq *aica-dsp-active* (- *aica-dsp-active* 1)))
  nil)
