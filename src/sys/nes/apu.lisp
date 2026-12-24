;;;; apu.lisp - the 2A03's APU: the frame counter and its IRQ, the status register (the channels: milestone 3).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NESDEV] "APU", "APU Frame Counter". The frame counter counts CPU cycles
;;;; from its last reset. In 4-step mode ($4017 bit 7 clear) its quarter frames
;;;; fall at cycles 7457, 14913, 22371 and 29829 (half frames at 14913 and 29829),
;;;; and it sets the frame interrupt flag at 29828 and 29829 and, with IRQs not
;;;; inhibited, 29830, the last its cycle 0 again (inhibited, 29830 clears it); in
;;;; 5-step mode at 7457, 14913, 22371 and 37281, no flag, 37282 its cycle 0. A
;;;; $4017 write resets it 4 CPU cycles after the write when the write falls on a
;;;; get cycle, 3 on a put cycle (the reset's cycle is the count's 0); in 5-step mode the reset also makes a quarter
;;;; and a half frame. Bit 6 set clears the flag at once. The flag is an IRQ
;;;; source while not inhibited; reading $4015 gives it in bit 6 and clears it at
;;;; the next get cycle's start, after which the counter may set it again in that
;;;; cycle. AccuracyCoin's "Frame Counter IRQ" gives these cycles [ACCURACYCOIN]
;;;; (its errors 6-7, A-D, E-H, I-M). The APU's get and put cycles alternate; a
;;;; get cycle is an even CPU cycle here (*CYCLES*), a choice of the alignment.
;;;; Each CPU cycle runs APU-CYCLE (mem.lisp).
;;;;
;;;; The channels ([NESDEV] "APU Length Counter", "APU Envelope", "APU Sweep",
;;;; "APU Triangle", "APU Noise", "APU DMC"): pulse 1 and 2, the triangle, the
;;;; noise, each a length counter (loaded from the table by its fourth register's
;;;; bits 3-7 while $4015 enables it, cleared when it disables it, clocked at each
;;;; half frame unless halted), the pulses' and the noise's envelopes and the
;;;; triangle's linear counter at each quarter frame, the pulses' sweeps at each
;;;; half frame. The DMC: its timer from the rate table counts CPU cycles; the
;;;; output unit plays 8 bits of its shift register, refilled from the one-byte
;;;; sample buffer, which the memory reader fills by a DMA (mem.lisp) from the
;;;; sample address ($C000 + 64 x $4012, wrapping to $8000) for 16 x $4013 + 1
;;;; bytes, looping or ending with its IRQ. $4015's read: bits 0-3 the lengths
;;;; not 0, 4 the DMC's bytes left, 6 the frame flag, 7 the DMC's IRQ flag; its
;;;; write enables the channels, starts or stops the DMC (its first DMA after
;;;; the write's delay of 3 or 4 cycles) and clears the DMC's IRQ flag.
;;;;
;;;; The sound ([NESDEV] "APU Pulse", "APU Triangle", "APU Noise", "APU
;;;; Mixer"): the pulses' timers count APU cycles over their 8-step duty
;;;; sequences (12.5%, 25%, 50%, 75% negated), silent with the length at 0, a
;;;; period below 8 or a sweep target past $7FF; the triangle's counts CPU
;;;; cycles over its 32 steps while its length and linear counter are not 0;
;;;; the noise's 15-bit LFSR shifts at its period (bit 0 XOR bit 1, or bit 6 in
;;;; mode 1), sounding while bit 0 is 0. The mixer's two nonlinear sums, then a
;;;; 37 Hz high-pass filter (the console's first; the others are not
;;;; described), at 48 kHz through lib's AUDIO-PUT, both sides the same.

(in-package :sys.nes)

(declaim (type u32 *fc-cycle*) (type u8 *fc-mode* *fc-inhibit* *fc-flag* *fc-reset-in* *fc-written* *fc-clear*))
(defparameter *fc-cycle* 0)             ; CPU cycles since the frame counter's reset
(defparameter *fc-mode* 0)              ; 1: 5-step
(defparameter *fc-inhibit* 0)           ; $4017 bit 6
(defparameter *fc-flag* 0)              ; the frame interrupt flag
(defparameter *fc-reset-in* 0)          ; CPU cycles to a written reset (0: none pending)
(defparameter *fc-written* 0)           ; the last value written to $4017
(defparameter *fc-clear* 0)             ; 1: a $4015 read's clear waits for the next get cycle

(defun get-cycle-p ()
  "the APU's get cycle: an even CPU cycle"
  (= (logand *cycles* 1) 0))

(declaim (type (simple-array u8 (32)) *len-table*) (type (simple-array u16 (16)) *dmc-rates*))
(defparameter *len-table* (make-array 32 :element-type 'u8 :initial-contents
                                      '(10 254 20 2 40 4 80 6 160 8 60 10 14 12 26 14
                                        12 16 24 18 48 20 96 22 192 24 72 26 16 28 32 30)))
;; the DMC's periods in CPU cycles, NTSC's and PAL's [NESDEV "APU DMC"]
(defparameter *dmc-rates-ntsc* (make-array 16 :element-type 'u16 :initial-contents
                                           '(428 380 340 320 286 254 226 214 190 160 142 128 106 84 72 54)))
(defparameter *dmc-rates-pal* (make-array 16 :element-type 'u16 :initial-contents
                                          '(398 354 316 298 276 236 210 198 176 148 132 118 98 78 66 50)))
;; the TV standard's periods (APU-POWER-ON fills them)
(defparameter *dmc-rates* (make-array 16 :element-type 'u16 :initial-element 0))
(declaim (type (simple-array u16 (16)) *dmc-rates-ntsc* *dmc-rates-pal*))

;; the four channels with a length counter: 0, 1 the pulses, 2 the triangle, 3 the noise
(declaim (type (simple-array u8 (4)) *len* *len-halt* *ch-on* *env-start* *env-div* *env-decay* *env-param*
               *env-const*)
         (type (simple-array u16 (2)) *sweep-period*) (type (simple-array u8 (2)) *sweep-reg* *sweep-div* *sweep-reload*)
         (type u8 *lin-counter* *lin-reload* *lin-flag*))
(defparameter *len* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *len-halt* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *ch-on* (make-array 4 :element-type 'u8 :initial-element 0))        ; $4015's bits 0-3
(defparameter *env-start* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *env-div* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *env-decay* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *env-param* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *env-const* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *sweep-period* (make-array 2 :element-type 'u16 :initial-element 0)) ; the pulses' timer periods
(defparameter *sweep-reg* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *sweep-div* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *sweep-reload* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *lin-counter* 0)
(defparameter *lin-reload* 0)
(defparameter *lin-flag* 0)
(declaim (type (simple-array u8 (2)) *pulse-duty*) (type u16 *tri-period*))
(defparameter *pulse-duty* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *tri-period* 0)

;; the DMC
(declaim (type u16 *dmc-timer* *dmc-addr* *dmc-left* *dmc-cur*) (type u8 *dmc-ctrl* *dmc-load* *dmc-len* *dmc-irq*
               *dmc-out* *dmc-shift* *dmc-bits* *dmc-silent* *dmc-buf* *dmc-buf-full* *dmc-dma* *dmc-start-in*))
(defparameter *dmc-ctrl* 0)             ; $4010
(defparameter *dmc-load* 0)             ; $4012
(defparameter *dmc-len* 0)              ; $4013
(defparameter *dmc-timer* 0)
(defparameter *dmc-addr* 0)             ; the reader's next address
(defparameter *dmc-cur* 0)
(defparameter *dmc-left* 0)             ; the reader's bytes left
(defparameter *dmc-irq* 0)              ; the DMC's IRQ flag
(defparameter *dmc-out* 0)              ; the output level, 7 bits
(defparameter *dmc-shift* 0)
(defparameter *dmc-bits* 8)
(defparameter *dmc-silent* 1)
(defparameter *dmc-buf* 0)
(defparameter *dmc-buf-full* 0)
(defparameter *dmc-dma* 0)              ; 1: a DMA scheduled (mem.lisp makes it)
(declaim (type u64 *dmc-dma-at*) (type u8 *dmc-abort*))
(defparameter *dmc-dma-at* 0)           ; the first CPU cycle its halt may take
(declaim (type u64 *dmc-reload-at* *dmc-zero-at*))
(defparameter *dmc-reload-at* 0)        ; the CPU cycle of the timer's last reload
(defparameter *dmc-zero-at* 0)          ; the CPU cycle the sample's bytes left last fell to 0
(defparameter *dmc-abort* 0)            ; 1: cut (DMC-CYCLE): its halt cycle only, no read
(defparameter *dmc-start-in* 0)         ; CPU cycles to a $4015 write's start of the sample

;;; ---- the channels' units, a frame counter's step each --------------------------------------------------

(defvoice nes-envelope (i 4)            ; the pulses' and the noise's: the triangle (2) has none
  (:while (/= i 2))
  (:let (start u8 (aref *env-start* i)) (decay u8 (aref *env-decay* i)))
  (:branch (:while (= start 1))
           (:set (aref *env-start* i) 0)
           (:set (aref *env-decay* i) 15)
           (:set (aref *env-div* i) (aref *env-param* i)))
  (:while (/= start 1))
  (:every (aref *env-param* i) :through (aref *env-div* i))
  (:branch (:while (> decay 0)) (:set (aref *env-decay* i) (- decay 1)))
  (:branch (:while (and (= decay 0) (= (aref *len-halt* i) 1))) (:set (aref *env-decay* i) 15)))

(defvoice nes-linear ()                 ; the triangle's linear counter
  (:branch (:while (= *lin-flag* 1)) (:set *lin-counter* *lin-reload*))
  (:branch (:while (and (/= *lin-flag* 1) (> *lin-counter* 0))) (:set *lin-counter* (- *lin-counter* 1)))
  (:branch (:while (= (aref *len-halt* 2) 0)) (:set *lin-flag* 0)))

(defun sweep-target (i)
  (declare (type u8 i))
  (let* ((p (aref *sweep-period* i)) (d (ash p (- (logand (aref *sweep-reg* i) 7)))))
    (declare (type u16 p d))
    (if (logbitp 3 (aref *sweep-reg* i))
        (max 0 (- p d (if (= i 0) 1 0)))
        (+ p d))))

(defvoice nes-length (i 4)
  (:while (and (= (aref *len-halt* i) 0) (> (aref *len* i) 0)))
  (:set (aref *len* i) (- (aref *len* i) 1)))

(defvoice nes-sweep (i 2)               ; the pulses' period, moved to its target
  (:let (r u8 (aref *sweep-reg* i)) (div u8 (aref *sweep-div* i)))
  (:let (reload u8 (if (or (= div 0) (= (aref *sweep-reload* i) 1)) 1 0)))
  (:branch (:while (and (= div 0) (logbitp 7 r) (/= (logand r 7) 0)
                        (>= (aref *sweep-period* i) 8) (<= (sweep-target i) #x7FF)))
           (:set (aref *sweep-period* i) (sweep-target i)))
  (:branch (:while (= reload 1))
           (:set (aref *sweep-div* i) (logand (ash r -4) 7))
           (:set (aref *sweep-reload* i) 0))
  (:branch (:while (= reload 0)) (:set (aref *sweep-div* i) (- div 1))))

;; the sound's timers and sequencers
(declaim (type (simple-array u16 (4)) *ch-timer*) (type (simple-array u8 (4)) *ch-step*)
         (type u16 *nz-lfsr*) (type u8 *nz-ctrl* *audio-on*) (type u64 *snd-acc*)
         (type single-float *hp-x* *hp-y*) (type (simple-array u16 (16)) *nz-periods*))
(defparameter *ch-timer* (make-array 4 :element-type 'u16 :initial-element 0))
(defparameter *ch-step* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *nz-lfsr* 1)
(defparameter *nz-ctrl* 0)              ; $400E
;; the noise's periods in CPU cycles, NTSC's and PAL's [NESDEV "APU Noise"]
(defparameter *nz-periods-ntsc* (make-array 16 :element-type 'u16 :initial-contents
                                            '(4 8 16 32 64 96 128 160 202 254 380 508 762 1016 2034 4068)))
(defparameter *nz-periods-pal* (make-array 16 :element-type 'u16 :initial-contents
                                           '(4 8 14 30 60 88 118 148 188 236 354 472 708 944 1890 3778)))
;; the TV standard's periods (APU-POWER-ON fills them)
(defparameter *nz-periods* (make-array 16 :element-type 'u16 :initial-element 0))
(declaim (type (simple-array u16 (16)) *nz-periods-ntsc* *nz-periods-pal*))
(defparameter *audio-on* 1)             ; 0: no samples made (the tests')
(defparameter *snd-acc* 0)              ; 48000 x CPU cycles, against *CPU-HZ* a sample
(defparameter *hp-x* 0.0)
(defparameter *hp-y* 0.0)

;;; ---- the channels ----------------------------------------------------------------------------------------

(defvoice nes-pulse (i 2)               ; a timer of the period + 1, then 8 steps of the duty's sequence
  (:every (aref *sweep-period* i) :through (aref *ch-timer* i))
  (:add (aref *ch-step* i) 1 3)
  (:on-off (logbitp (- 7 (aref *ch-step* i)) (case (aref *pulse-duty* i) (0 #x40) (1 #x60) (2 #x78) (t #x9F)))
         (if (or (= (aref *len* i) 0) (< (aref *sweep-period* i) 8) (> (sweep-target i) #x7FF))
             0
             (if (= (aref *env-const* i) 1) (aref *env-param* i) (aref *env-decay* i)))))

(defvoice nes-triangle ()               ; 32 steps, down and up, while both of its counters are not 0
  (:every *tri-period* :through (aref *ch-timer* 2))
  (:while (and (> (aref *len* 2) 0) (> *lin-counter* 0)))
  (:add (aref *ch-step* 2) 1 5)
  (:wave (let ((s (aref *ch-step* 2)))
           (declare (type u8 s))
           (if (< s 16) (- 15 s) (- s 16)))
         1))

(defvoice nes-noise ()                  ; a 15-bit LFSR at the rate table's period
  (:every (- (aref *nz-periods* (logand *nz-ctrl* 15)) 1) :through (aref *ch-timer* 3))
  (:shift *nz-lfsr* :right 15
          (logxor (logand *nz-lfsr* 1) (logand (ash *nz-lfsr* (if (logbitp 7 *nz-ctrl*) -6 -1)) 1)))
  (:on-off (not (logbitp 0 *nz-lfsr*))
         (if (= (aref *len* 3) 0)
             0
             (if (= (aref *env-const* 3) 1) (aref *env-param* 3) (aref *env-decay* 3)))))

(defvoices nes-pulses (nes-pulse))
(defvoices nes-triangle-noise (nes-triangle nes-noise))

(defvoices quarter-frame (nes-envelope nes-linear))
(defvoices half-frame (nes-length nes-sweep))

(defun dmc-irq-set (on)
  (declare (type u8 on))
  (setq *dmc-irq* on)
  (irq-set +irq-dmc+ on)
  nil)

(defun dmc-restart ()
  (setq *dmc-cur* (logior #xC000 (ash *dmc-load* 6)) *dmc-left* (+ (* *dmc-len* 16) 1))
  nil)

(defun dmc-byte (v)
  "the DMA's byte V into the sample buffer: the reader on, the sample's end; a DMA that went on past a stop
   ($4015) fills the buffer and leaves the stopped sample stopped, looping or not"
  (declare (type u8 v))
  (setq *dmc-buf* v *dmc-buf-full* 1 *dmc-dma* 0
        *dmc-cur* (if (= *dmc-cur* #xFFFF) #x8000 (+ *dmc-cur* 1)))
  (when (> *dmc-left* 0)
    (setq *dmc-left* (- *dmc-left* 1))
    (when (= *dmc-left* 0)
      (setq *dmc-zero-at* *cycles*)
      (cond ((logbitp 6 *dmc-ctrl*) (dmc-restart))
            ((logbitp 7 *dmc-ctrl*) (dmc-irq-set 1))
            (t nil))))
  nil)

(defun dmc-want (load)
  "the memory reader asks for a byte when the buffer is empty and the sample has bytes left: the DMA's halt
   scheduled on the next get cycle after a $4015 start (LOAD 1), on the next put cycle after a reload
   [NESDEV \"DMA\": load DMA, reload DMA]"
  (declare (type u8 load))
  (when (and (= *dmc-buf-full* 0) (> *dmc-left* 0) (= *dmc-dma* 0))
    (let ((n (+ *cycles* 1)))
      (declare (type u64 n))
      ;; a get cycle is an even CPU cycle (GET-CYCLE-P)
      (setq *dmc-dma* 1 *dmc-abort* 0
            *dmc-dma-at* (if (= (logand n 1) (if (= load 1) 0 1)) n (+ n 1)))))
  nil)

(defvoice nes-dmc ()                    ; the DMC's timer counts APU cycles, which begin on get cycles; its output unit
  (:while (get-cycle-p))                ; plays 8 bits of the shift register, refilled from the sample buffer
  (:every (- (ash (aref *dmc-rates* (logand *dmc-ctrl* 15)) -1) 1) :through *dmc-timer*)
  (:set *dmc-reload-at* *cycles*)
  (:branch (:while (and (= *dmc-silent* 0) (logbitp 0 *dmc-shift*) (<= *dmc-out* 125))) (:set *dmc-out* (+ *dmc-out* 2)))
  (:branch (:while (and (= *dmc-silent* 0) (not (logbitp 0 *dmc-shift*)) (>= *dmc-out* 2)))
           (:set *dmc-out* (- *dmc-out* 2)))
  (:set *dmc-shift* (ash *dmc-shift* -1))
  (:set *dmc-bits* (- *dmc-bits* 1))
  (:while (= *dmc-bits* 0))
  (:set *dmc-bits* 8)
  (:branch (:while (/= *dmc-buf-full* 1)) (:set *dmc-silent* 1))
  (:branch (:while (= *dmc-buf-full* 1))
           (:set *dmc-silent* 0)
           (:set *dmc-shift* *dmc-buf*)
           (:set *dmc-buf-full* 0))
  ;; a reload that empties the shift register has the DMA halt the CPU on the next cycle, a put [ACCURACYCOIN
  ;; "DMC Reload Timing"]
  (:do (dmc-want 0))
  ;; the sample ended or was stopped in the APU cycle before: the DMA starts all the same and is cut after its halt
  ;; cycle ("explicit" and "implicit abort" [NESDEV "DMA"])
  (:branch (:while (and (= *dmc-dma* 0) (= *dmc-buf-full* 0) (= *dmc-left* 0)
                        (<= (- *cycles* *dmc-zero-at*) 2) (> *cycles* *dmc-zero-at*)))
           (:set *dmc-dma* 1)
           (:set *dmc-abort* 1)
           (:set *dmc-dma-at* (+ *cycles* 1)))
  (:level *dmc-out*))

;; the mixer's two nonlinear sums and the console's high-pass filter, at 48 kHz of the CPU's clock
(defvoice nes-output ()
  (:while (= *audio-on* 1))
  (:every *cpu-hz* :by 48000 *snd-acc*)
  (:let (p s32 (voices-level (nes-pulse))))
  (:let (pa single-float (if (= p 0) 0.0 (/ 95.88 (+ (/ 8128.0 (float p 1.0)) 100.0))))
        (tt single-float (+ (/ (float (voices-level (nes-triangle)) 1.0) 8227.0)
                            (/ (float (voices-level (nes-noise)) 1.0) 12241.0)
                            (/ (float (voices-level (nes-dmc)) 1.0) 22638.0))))
  (:let (tn single-float (if (= tt 0.0) 0.0 (/ 159.79 (+ (/ 1.0 tt) 100.0)))))
  (:let (x single-float (+ pa tn)))
  (:set *hp-y* (+ (- x *hp-x*) (* 0.99517 *hp-y*)))
  (:set *hp-x* x)
  (:do (audio-put *hp-y* *hp-y*)))

(defvoices nes-dmc-unit (nes-dmc))
(defvoices nes-output-clock (nes-output))

(defun sound-cycle ()
  "one CPU cycle of the channels' timers, and a sample when one is due"
  (when (not (get-cycle-p))
    (nes-pulses))                       ; the pulses count APU cycles
  (nes-triangle-noise)
  (nes-output-clock)
  nil)

(defun dmc-cycle ()
  "one CPU cycle of the DMC: a pending start, its timer, the output unit"
  (when (and (> *dmc-start-in* 0) (= (setq *dmc-start-in* (- *dmc-start-in* 1)) 0))
    (when (= *dmc-left* 0) (dmc-restart))
    (dmc-want 1))
  (nes-dmc-unit)
  nil)

(defun fc-flag-set (on)
  "the frame interrupt flag ON or off, and the IRQ it asserts while not inhibited"
  (declare (type u8 on))
  (setq *fc-flag* on)
  (irq-set +irq-frame+ (if (and (= on 1) (= *fc-inhibit* 0)) 1 0))
  nil)

(defun apu-cycle ()
  "one CPU cycle of the APU: a pending frame counter reset, then the counter's step"
  (if (and (> *fc-reset-in* 0) (= (setq *fc-reset-in* (- *fc-reset-in* 1)) 0))
      (progn
        (setq *fc-cycle* 0)
        (when (= *fc-mode* 1) (quarter-frame) (half-frame)))
      (setq *fc-cycle* (+ *fc-cycle* 1)))
  (when (and (= *fc-clear* 1) (get-cycle-p))
    (setq *fc-clear* 0)
    (fc-flag-set 0))
  (dmc-cycle)
  (sound-cycle)
  ;; the steps in CPU cycles, NTSC's 7457 14913 22371 29829 (37281), PAL's 8313 16627 24939 33253 (41565)
  ;; [NESDEV "APU Frame Counter"]
  (let* ((c *fc-cycle*) (pal (= *tv* 2))
         (s1 (if pal 8313 7457)) (s2 (if pal 16627 14913)) (s3 (if pal 24939 22371)) (s4 (if pal 33253 29829))
         (s5 (if pal 41565 37281)))
    (declare (type u32 c s1 s2 s3 s4 s5))
    (cond ((or (= c s1) (= c s3)) (quarter-frame))
          ((= c s2) (quarter-frame) (half-frame))
          ((= *fc-mode* 0)
           (cond ((= c (- s4 1)) (fc-flag-set 1))
                 ((= c s4) (quarter-frame) (half-frame) (fc-flag-set 1))
                 ((= c (+ s4 1)) (fc-flag-set (if (= *fc-inhibit* 0) 1 0)) (setq *fc-cycle* 0))
                 (t nil)))
          ((= c s5) (quarter-frame) (half-frame))
          ((= c (+ s5 1)) (setq *fc-cycle* 0))
          (t nil)))
  nil)

(defun apu-status ()
  "$4015 read: the lengths not 0 (bits 0-3), the DMC's bytes left (4), the frame flag (6, cleared at the next
   get cycle), the DMC's IRQ flag (7)"
  (setq *fc-clear* 1)
  (logior (if (> (aref *len* 0) 0) 1 0) (if (> (aref *len* 1) 0) 2 0) (if (> (aref *len* 2) 0) 4 0)
          (if (> (aref *len* 3) 0) 8 0) (if (> *dmc-left* 0) #x10 0) (ash *fc-flag* 6) (ash *dmc-irq* 7)))

(defun len-load (i v)
  "channel I's fourth register's write V: its length from the table while the channel is on"
  (declare (type u8 i v))
  (when (= (aref *ch-on* i) 1) (setf (aref *len* i) (aref *len-table* (ash v -3))))
  nil)

;; the registers the CPU writes, at their addresses; $4015's read is APU-STATUS. $4009, $400D and the addresses
;; between are no register.
(defdevice apu :size #x10000 :width 8)
(defdevreg apu pulse-ctrl (#x4000 :count 2 :stride 4) :access :wo :keep 0
  :write ((setf (aref *len-halt* i) (bit-at v 5) (aref *env-const* i) (bit-at v 4) (aref *env-param* i) (logand v 15)
                (aref *pulse-duty* i) (ash v -6))))
(defdevreg apu pulse-sweep (#x4001 :count 2 :stride 4) :access :wo :keep 0
  :write ((setf (aref *sweep-reg* i) v (aref *sweep-reload* i) 1)))
(defdevreg apu pulse-period-low (#x4002 :count 2 :stride 4) :access :wo :keep 0
  :write ((setf (aref *sweep-period* i) (logior (logand (aref *sweep-period* i) #x700) v))))
(defdevreg apu pulse-period-high (#x4003 :count 2 :stride 4) :access :wo :keep 0
  :write ((setf (aref *sweep-period* i) (logior (logand (aref *sweep-period* i) #xFF) (ash (logand v 7) 8))
                (aref *env-start* i) 1 (aref *ch-step* i) 0)
          (len-load i v)))
(defdevreg apu tri-linear #x4008 :access :wo :keep 0
  :write ((setf (aref *len-halt* 2) (bit-at v 7)) (setq *lin-reload* (logand v #x7F))))
(defdevreg apu tri-period-low #x400A :access :wo :keep 0
  :write ((setq *tri-period* (logior (logand *tri-period* #x700) v))))
(defdevreg apu tri-period-high #x400B :access :wo :keep 0
  :write ((len-load 2 v) (setq *lin-flag* 1 *tri-period* (logior (logand *tri-period* #xFF) (ash (logand v 7) 8)))))
(defdevreg apu noise-ctrl #x400C :access :wo :keep 0
  :write ((setf (aref *len-halt* 3) (bit-at v 5) (aref *env-const* 3) (bit-at v 4) (aref *env-param* 3) (logand v 15))))
(defdevreg apu noise-period #x400E :access :wo :keep 0 :write ((setq *nz-ctrl* v)))
(defdevreg apu noise-length #x400F :access :wo :keep 0 :write ((len-load 3 v) (setf (aref *env-start* 3) 1)))
(defdevreg apu dmc-ctrl #x4010 :access :wo :keep 0
  :write ((setq *dmc-ctrl* v)
          ;; written in the cycle the timer reloads: it reloads with the new rate [ACCURACYCOIN "DMC Reload Timing"]
          (when (= *dmc-reload-at* *cycles*)
            (setq *dmc-timer* (- (ash (aref *dmc-rates* (logand v 15)) -1) 1)))
          (when (= (bit-at v 7) 0) (dmc-irq-set 0))))
(defdevreg apu dmc-level #x4011 :access :wo :keep 0 :write ((setq *dmc-out* (logand v #x7F))))
(defdevreg apu dmc-address #x4012 :access :wo :keep 0 :write ((setq *dmc-load* v)))
(defdevreg apu dmc-length #x4013 :access :wo :keep 0 :write ((setq *dmc-len* v)))
(defdevreg apu status #x4015 :access :wo :keep 0
  :write ((dotimes (c 4)
            (setf (aref *ch-on* c) (if (logbitp c v) 1 0))
            (when (= (aref *ch-on* c) 0) (setf (aref *len* c) 0)))
          (dmc-irq-set 0)
          (if (logbitp 4 v)
              ;; the load DMA halts on the get cycle of the second APU cycle after the write [NESDEV "DMA"]
              (setq *dmc-start-in* (if (get-cycle-p) 3 2))
              ;; the sample stops; a DMA already scheduled goes on (DMC-CYCLE: one about to be, "explicit abort")
              (progn
                (when (> *dmc-left* 0) (setq *dmc-zero-at* *cycles*))
                (setq *dmc-left* 0 *dmc-start-in* 0)))))
(defdevreg apu frame-counter #x4017 :access :wo :keep 0
  :write ((setq *fc-written* v *fc-mode* (bit-at v 7) *fc-inhibit* (bit-at v 6)
                *fc-reset-in* (if (get-cycle-p) 4 3))
          (when (= *fc-inhibit* 1) (fc-flag-set 0))))
(define-device-access apu :read apu-register-read :write apu-write)

(defun apu-power-on (reset)
  "the APU at power on (RESET 0: as if $4017 were written 0) or reset ($4017's last value written again)"
  (declare (type u8 reset))
  (when (= reset 0) (setq *fc-written* 0 *fc-flag* 0))
  (dotimes (i 16)
    (setf (aref *dmc-rates* i) (if (= *tv* 2) (aref *dmc-rates-pal* i) (aref *dmc-rates-ntsc* i))
          (aref *nz-periods* i) (if (= *tv* 2) (aref *nz-periods-pal* i) (aref *nz-periods-ntsc* i))))
  (setq *fc-cycle* 0 *fc-reset-in* 0 *fc-clear* 0)
  (dotimes (i 4) (setf (aref *len* i) 0 (aref *ch-on* i) 0))
  (setq *dmc-ctrl* 0 *dmc-left* 0 *dmc-irq* 0 *dmc-buf-full* 0 *dmc-dma* 0 *dmc-abort* 0 *dmc-zero-at* 0
        *dmc-start-in* 0 *dmc-bits* 8
        *dmc-silent* 1
        *dmc-timer* (- (ash (aref *dmc-rates* 0) -1) 1))
  (irq-set +irq-dmc+ 0)
  (setq *nz-lfsr* 1 *snd-acc* 0 *hp-x* 0.0 *hp-y* 0.0)
  (apu-write #x4017 *fc-written*)
  nil)
