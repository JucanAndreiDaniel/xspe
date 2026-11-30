;;;; spu.lisp - the SPU: 24 ADPCM voices, ADSR, noise, CD audio input, SPU RAM, IRQ9; audio out.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "Sound Processing Unit (SPU)": 512 KiB of sound RAM, 24 voices
;;;; playing SPU-ADPCM (16-byte blocks of 28 samples: a shift/filter byte, a
;;;; flag byte, 4-bit samples; "Flag Bits": loop end, loop repeat, loop
;;;; start) at a pitch (1000h = 44100 Hz) with 4-point Gaussian
;;;; interpolation ("4-Point Gaussian Interpolation", the table below), an
;;;; ADSR envelope ("Envelope Operation depending on Shift/Step/Mode/
;;;; Direction"), left and right volumes (fixed, or sweeping by the same
;;;; envelope), pitch modulation by the voice before, noise instead of the
;;;; samples ("SPU Noise Generator"); the CD audio input (CD-DA and
;;;; XA-ADPCM from the CD-ROM controller, through the CD's own volume
;;;; matrix ATV0-ATV3, then AVOLL/AVOLR); the main volume; IRQ9 when a voice
;;;; or a transfer touches the IRQ address (ATTR.6). Registers at
;;;; 1F801C00h-1F801FFFh, all 16-bit; transfers by the FIFO (1F801DA8h,
;;;; ATTR mode 1) or DMA4 (modes 2 and 3) at the transfer address.
;;;;
;;;; The capture buffers ("Capture Interrupt"): each sample, the CD input's
;;;; left and right (after the CD volume matrix) and voices 1 and 3's
;;;; outputs are written to SPU RAM at 000h, 400h, 800h and C00h + 2 x the
;;;; capture position (0-1FFh, STATX.11 its upper half), which raises IRQ9
;;;; when it reaches the IRQ address (with RAM_CTRL bits 2-3 not both 0).
;;;;
;;;; Reverb ("SPU Reverb Formula"): the voices with EON (and the CD input
;;;; with ATTR.2) go, by vLIN/vRIN, through the same-side and different-side
;;;; reflections, the four combs and the two all-pass filters in the work
;;;; area (ESA up to 7FFFEh, its address moving a sample at 22050 Hz),
;;;; written only with ATTR.7, out by EVOLL/EVOLR into the mix. The input is
;;;; two samples averaged and the output held for two (approximate: the
;;;; hardware resamples with a 39-tap FIR filter). Without ATTR.7 the
;;;; reverb is silent here; the hardware still reads its buffer then ("Reverb
;;;; Disable"), which with a work area not cleared gives noise this keeps
;;;; out (approximate).
;;;;
;;;; Not modelled yet: sweep phase inversion; vIIR's -8000h quirk.
;;;;
;;;; The SPU runs a sample every 768 CPU cycles (44.1 kHz), in batches at
;;;; its event; the stereo output goes to the platform at 48 kHz (linear
;;;; interpolation), 256 frames a block (host-audio-block, -period,
;;;; hosts.lisp), unless audio is off (*AUDIO-ON* 0).

(in-package :sys.ps1)

(defconstant spu-cycles 768)            ; 33868800 / 44100
(defconstant spu-batch 32)              ; samples an event

;; [PSXSPX] "4-Point Gaussian Interpolation": the 512 entries
(declaim (type (simple-array (signed-byte 32) (512)) *gauss*))
(defparameter *gauss*
  (make-array 512 :element-type '(signed-byte 32) :initial-contents '(
    -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1
    0 0 0 0 0 0 0 1 1 1 1 2 2 2 3 3
    3 4 4 5 5 6 7 7 8 9 9 10 11 12 13 14
    15 16 17 18 19 21 22 24 25 27 28 30 32 33 35 37
    39 41 44 46 48 51 53 56 58 61 64 67 70 73 77 80
    84 87 91 95 99 103 107 111 116 120 125 130 135 140 145 150
    156 161 167 173 179 186 192 199 205 212 219 227 234 242 250 257
    266 274 283 291 300 309 319 328 338 348 358 369 379 390 401 412
    424 436 448 460 473 485 498 512 525 539 553 567 582 597 612 627
    643 659 675 692 708 726 743 761 779 797 816 835 854 874 894 914
    935 956 977 999 1020 1043 1066 1089 1112 1136 1160 1184 1209 1234 1260 1286
    1312 1339 1366 1394 1422 1450 1479 1508 1537 1567 1598 1628 1660 1691 1723 1756
    1789 1822 1856 1890 1924 1959 1995 2031 2067 2104 2141 2179 2217 2256 2295 2334
    2374 2415 2456 2497 2539 2582 2624 2668 2712 2756 2801 2846 2892 2938 2985 3032
    3079 3128 3176 3225 3275 3325 3376 3427 3479 3531 3584 3637 3691 3745 3799 3855
    3910 3967 4023 4081 4138 4197 4255 4315 4374 4435 4495 4557 4619 4681 4744 4807
    4871 4935 5000 5065 5131 5197 5264 5332 5399 5468 5536 5606 5676 5746 5817 5888
    5959 6032 6104 6177 6251 6325 6400 6475 6550 6626 6702 6779 6856 6934 7012 7091
    7170 7249 7329 7409 7490 7571 7653 7735 7817 7900 7983 8066 8150 8234 8319 8404
    8489 8575 8661 8748 8834 8922 9009 9097 9185 9273 9362 9451 9541 9630 9720 9811
    9901 9992 10083 10174 10266 10358 10450 10542 10635 10727 10820 10913 11007 11100 11194 11288
    11382 11476 11571 11665 11760 11855 11950 12045 12140 12236 12331 12427 12522 12618 12714 12809
    12905 13001 13097 13193 13289 13385 13481 13577 13673 13769 13865 13961 14056 14152 14248 14343
    14439 14534 14630 14725 14820 14915 15010 15104 15199 15293 15387 15481 15575 15669 15762 15855
    15948 16041 16133 16226 16317 16409 16500 16592 16682 16773 16863 16953 17042 17131 17220 17308
    17396 17484 17571 17658 17744 17830 17916 18001 18086 18170 18254 18337 18420 18502 18584 18665
    18746 18826 18905 18985 19063 19141 19219 19295 19372 19447 19522 19597 19671 19744 19816 19888
    19959 20030 20100 20169 20238 20306 20373 20439 20505 20570 20634 20698 20760 20822 20884 20944
    21004 21063 21121 21178 21235 21290 21345 21399 21452 21505 21556 21607 21657 21706 21754 21801
    21848 21893 21938 21982 22025 22066 22107 22148 22187 22225 22262 22299 22334 22369 22402 22435
    22467 22498 22527 22556 22584 22611 22637 22662 22686 22709 22731 22752 22772 22791 22809 22826
    22842 22857 22872 22885 22897 22908 22918 22927 22935 22942 22948 22953 22957 22960 22962 22963  )))

(declaim (type (simple-array (unsigned-byte 16) (512)) *spu-reg*)
         (type (simple-array (unsigned-byte 8) (524288)) *spu-ram*)
         (type (simple-array (unsigned-byte 32) (24)) *v-addr* *v-repeat* *v-counter* *v-envctr* *v-flags*)
         (type (simple-array (signed-byte 32) (24)) *v-env* *v-prev1* *v-prev2* *v-out* *v-voll* *v-volr*)
         (type (simple-array (unsigned-byte 8) (24)) *v-phase*)
         (type (simple-array (signed-byte 16) (768)) *v-buf*)
         (type u32 *spu-tsa* *spu-endx* *spu-stat-irq* *spu-noise-timer* *spu-out-n* *spu-out-buf*
               *cd-wr* *cd-rd* *spu-rs-acc*)
         (type s32 *spu-noise*)
         (type u64 *spu-next* *spu-periods*)
         (type (simple-array (signed-byte 16) (16384)) *cd-ring-l* *cd-ring-r*)
         (type u8 *audio-on*))
(defparameter *spu-reg* (make-array 512 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *spu-ram* (make-array 524288 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *v-addr* (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *v-repeat* (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *v-counter* (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *v-envctr* (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *v-flags* (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0))  ; the block's flag byte
(defparameter *v-env* (make-array 24 :element-type '(signed-byte 32) :initial-element 0))
(defparameter *v-prev1* (make-array 24 :element-type '(signed-byte 32) :initial-element 0))
(defparameter *v-prev2* (make-array 24 :element-type '(signed-byte 32) :initial-element 0))
(defparameter *v-out* (make-array 24 :element-type '(signed-byte 32) :initial-element 0))
(defparameter *v-voll* (make-array 24 :element-type '(signed-byte 32) :initial-element 0))
(defparameter *v-volr* (make-array 24 :element-type '(signed-byte 32) :initial-element 0))
(defparameter *v-phase* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))  ; 0 off 1 attack 2 decay 3 sustain 4 release
;; each voice's decoded block: 3 samples of the block before, then its 28
(defparameter *v-buf* (make-array 768 :element-type '(signed-byte 16) :initial-element 0))
(defparameter *spu-tsa* 0)              ; the transfer's current byte address
(defparameter *spu-endx* 0)
(defparameter *spu-stat-irq* 0)
(defparameter *spu-noise* 1)
(defparameter *spu-noise-timer* 0)
(defparameter *spu-next* #xFFFFFFFFFFFFFFFF)  ; the cycle of the next sample
(defparameter *spu-out-n* 0)            ; frames in the output block
(defparameter *spu-out-buf* 0)          ; staging: 256 frames of big-endian f32 L R
(defparameter *spu-periods* 0)
(defparameter *spu-rs-acc* 0)
(defparameter *audio-on* 1)
;; CD audio (CD-DA and XA-ADPCM), 44.1 kHz stereo, a ring
(defparameter *cd-ring-l* (make-array 16384 :element-type '(signed-byte 16) :initial-element 0))
(defparameter *cd-ring-r* (make-array 16384 :element-type '(signed-byte 16) :initial-element 0))
(defparameter *cd-wr* 0)
(defparameter *cd-rd* 0)
;; reverb: the work area's current address, the input being averaged, the output held
(declaim (type u32 *rv-cur* *rv-phase*) (type s32 *rv-inl* *rv-inr* *rv-outl* *rv-outr*))
(defparameter *rv-cur* 0)
(defparameter *rv-phase* 0)
(defparameter *rv-inl* 0)
(defparameter *rv-inr* 0)
(defparameter *rv-outl* 0)
(defparameter *rv-outr* 0)

(declaim (type u32 *spu-capture*))
(defparameter *spu-capture* 0)          ; the capture position, 0-1FFh

(defmacro sreg (off) `(aref *spu-reg* (ash ,off -1)))   ; OFF: from 1F801C00h
(defmacro vreg (v r) `(aref *spu-reg* (+ (* 8 ,v) (ash ,r -1))))

(defmacro clamp16 (x)
  (let ((s (gensym "X")))
    `(let ((,s ,x)) (cond ((< ,s -32768) -32768) ((> ,s 32767) 32767) (t ,s)))))

(defun spu-irq-check (addr)
  "SPU RAM byte ADDR is accessed: IRQ9 when it is the IRQ address's 16-byte block"
  (declare (type u32 addr))
  (let ((attr (sreg #x1AA)))
    (when (and (logbitp 15 attr) (logbitp 6 attr) (= *spu-stat-irq* 0)
               (= (logand addr #x7FFF0) (logand (* 8 (sreg #x1A4)) #x7FFF0)))
      (setq *spu-stat-irq* 1)
      (irq-raise +irq-spu+)))
  nil)

(defun spu-reset ()
  (dotimes (i 512) (setf (aref *spu-reg* i) 0))
  (dotimes (v 24) (setf (aref *v-phase* v) 0 (aref *v-env* v) 0))
  (setq *spu-tsa* 0 *spu-endx* 0 *spu-stat-irq* 0 *spu-noise* 1 *spu-noise-timer* 0 *spu-out-n* 0
        *cd-wr* 0 *cd-rd* 0 *spu-rs-acc* 0
        *spu-out-buf* (stage-alloc 2048))
  (setq *spu-next* (+ *now* (* spu-cycles spu-batch)))
  (sched-at ev-spu *spu-next*)
  nil)

;;; ---- ADPCM -------------------------------------------------------------------------------

(defun adpcm-pos (f) (declare (type u32 f)) (case f (0 0) (1 60) (2 115) (3 98) (t 122)))
(defun adpcm-neg (f) (declare (type u32 f)) (case f (0 0) (1 0) (2 -52) (3 -55) (t -60)))

(defun v-decode (v)
  "voice V's block at its address into its buffer (the last 3 samples kept before it)"
  (declare (type u8 v))
  (let* ((a (logand (aref *v-addr* v) #x7FFF0)) (b (* 32 v))
         (hdr (aref *spu-ram* a)) (shift (logand hdr 15)) (filter (logand (ash hdr -4) 7))
         (shift2 (if (> shift 12) 9 shift))
         (p1 (aref *v-prev1* v)) (p2 (aref *v-prev2* v)))
    (declare (type s32 p1 p2))
    (spu-irq-check a)
    (setf (aref *v-flags* v) (aref *spu-ram* (+ a 1)))
    (dotimes (k 3) (setf (aref *v-buf* (+ b k)) (aref *v-buf* (+ b 28 k))))
    (dotimes (i 28)
      (let* ((byte (aref *spu-ram* (+ a 2 (ash i -1))))
             (nib (if (logbitp 0 i) (ash byte -4) (logand byte 15)))
             (s (* (sext 4 nib) (ash 1 (- 12 shift2))))
             (x (clamp16 (+ s (ash (+ (* p1 (adpcm-pos filter)) (* p2 (adpcm-neg filter)) 32) -6)))))
        (declare (type s32 s x))
        (setf (aref *v-buf* (+ b 3 i)) x)
        (setq p2 p1 p1 x)))
    (setf (aref *v-prev1* v) p1 (aref *v-prev2* v) p2)
    ;; "Loop Start: Copy current address to [1F801C0Eh+N*10h]"
    (when (logbitp 2 (aref *v-flags* v))
      (setf (aref *v-repeat* v) a)))
  nil)

(defun v-next-block (v)
  "voice V leaves its block: \"Loop End\" jumps to the repeat address (and
   without \"Loop Repeat\" releases, the envelope at zero), else the next block"
  (declare (type u8 v))
  (let ((f (aref *v-flags* v)))
    (if (logbitp 0 f)
        (progn
          (setq *spu-endx* (logior *spu-endx* (ash 1 v)))
          (setf (aref *v-addr* v) (aref *v-repeat* v))
          (unless (logbitp 1 f)
            (setf (aref *v-phase* v) 4 (aref *v-env* v) 0)))
        (setf (aref *v-addr* v) (logand (+ (aref *v-addr* v) 16) #x7FFFF))))
  (v-decode v))

;;; ---- envelopes ----------------------------------------------------------------------------

(defun env-step (level counter exp decr shift step)
  "one 44.1 kHz step of an envelope at LEVEL with its COUNTER, by [PSXSPX]'s
   \"Envelope Operation\" -> the new level + 65536 * the new counter"
  (declare (type s32 level) (type u32 counter exp decr shift step))
  (let* ((st (if (= decr 1) (- step 8) (- 7 step)))
         (adsr-step (* st (ash 1 (max 0 (- 11 shift)))))   ; (a product: ash of a negative traps in ctil)
         (inc (ash #x8000 (- (max 0 (- shift 11))))))
    (declare (type s32 st adsr-step inc))
    (cond ((and (= exp 1) (= decr 0) (> level #x6000))
           (cond ((< shift 10) (setq adsr-step (ash adsr-step -2)))
                 ((>= shift 11) (setq inc (ash inc -2)))
                 (t (setq adsr-step (ash adsr-step -1) inc (ash inc -1)))))
          ((and (= exp 1) (= decr 1))
           (setq adsr-step (ash (* adsr-step level) -15))))
    (unless (and (= step 3) (= shift 31))
      (setq inc (max inc 1)))
    (let ((c (+ counter inc)))
      (if (not (logbitp 15 c))
          (+ (logand level #xFFFF) (* 65536 c))
          (let ((l (+ level adsr-step)))
            (setq l (if (= decr 0) (clamp16 l) (max l 0)))
            (+ (logand l #xFFFF) 0))))))

(defun v-envelope (v)
  "voice V's ADSR, a sample"
  (declare (type u8 v))
  (let* ((ph (aref *v-phase* v)) (a1 (vreg v 8)) (a2 (vreg v #xA)) (lv (aref *v-env* v))
         (r 0))
    (declare (type u64 r))
    (case ph
      (1 (setq r (env-step lv (aref *v-envctr* v) (bit-at a1 15) 0 (bit-field a1 10 5) (bit-field a1 8 2))))
      (2 (setq r (env-step lv (aref *v-envctr* v) 1 1 (bit-field a1 4 4) 0)))
      (3 (setq r (env-step lv (aref *v-envctr* v) (bit-at a2 15) (bit-at a2 14) (bit-field a2 8 5) (bit-field a2 6 2))))
      (4 (setq r (env-step lv (aref *v-envctr* v) (bit-at a2 5) 1 (bit-field a2 0 5) 0)))
      (t (return-from v-envelope nil)))
    (let ((l (sext 16 (logand r #xFFFF))))
      (setf (aref *v-env* v) l (aref *v-envctr* v) (logand (ash r -16) #xFFFF))
      (cond ((and (= ph 1) (>= l #x7FFF)) (setf (aref *v-phase* v) 2 (aref *v-envctr* v) 0))
            ((and (= ph 2) (<= l (* (+ (logand a1 15) 1) #x800))) (setf (aref *v-phase* v) 3 (aref *v-envctr* v) 0))
            ((and (= ph 4) (<= l 0)) (setf (aref *v-env* v) 0 (aref *v-phase* v) 0)))))
  nil)

(defun vol-level (r)
  "a volume register: direct mode's level (bit 15 0: the value * 2); a sweep's target end (approximate)"
  (declare (type u16 r))
  (if (logbitp 15 r)
      (if (logbitp 13 r) 0 #x7FFF)
      (* 2 (sext 15 (logand r #x7FFF)))))

;;; ---- a sample ------------------------------------------------------------------------------

(defun spu-noise-step ()
  (let* ((attr (sreg #x1AA)) (nshift (bit-field attr 10 4)) (nstep (+ 4 (bit-field attr 8 2)))
         (tm (- (sext 32 *spu-noise-timer*) nstep))
         (n *spu-noise*)
         (parity (logxor (bit-at n 15) (bit-at n 12) (bit-at n 11) (bit-at n 10) 1)))
    (declare (type s32 tm))
    (when (< tm 0)
      (setq *spu-noise* (sext 16 (wrap 16 (+ (* n 2) parity))))
      (setq tm (+ tm (ash #x20000 (- nshift))))
      (when (< tm 0) (setq tm (+ tm (ash #x20000 (- nshift))))))
    (setq *spu-noise-timer* (wrap 32 tm)))
  nil)

(defun cd-ring-push (l r)
  (declare (type s32 l r))
  (let ((w *cd-wr*))
    (when (< (wrap 14 (- w *cd-rd*)) 16000)
      (setf (aref *cd-ring-l* w) (clamp16 l) (aref *cd-ring-r* w) (clamp16 r))
      (setq *cd-wr* (wrap 14 (+ w 1)))))
  nil)

(defun spu-capture-write (base v)
  "sample V to capture buffer BASE (000h, 400h, 800h, C00h) at the capture position"
  (declare (type u32 base) (type s32 v))
  (let ((a (+ base (* 2 *spu-capture*))))
    (setf (aref *spu-ram* a) (logand v #xFF) (aref *spu-ram* (+ a 1)) (logand (ash v -8) #xFF))
    (unless (= (logand (sreg #x1AC) #xC) 0)
      (spu-irq-check a)))
  nil)

(defun rv-addr (off)
  "the work area's byte address OFF bytes from the current one, wrapped within ESA..7FFFEh"
  (declare (type s32 off))
  (let* ((base (logand (* 8 (sreg #x1A2)) #x7FFFE)) (size (- #x80000 base)))
    (if (= size 0)
        base
        (+ base (mod (+ (- *rv-cur* base) off) size)))))

(defun rv-read (off)
  (declare (type s32 off))
  (let ((a (rv-addr off)))
    (sext 16 (logior (aref *spu-ram* a) (ash (aref *spu-ram* (+ a 1)) 8)))))

(defun rv-write (off v)
  (declare (type s32 off v))
  (when (logbitp 7 (sreg #x1AA))
    (let ((a (rv-addr off)) (x (clamp16 v)))
      (setf (aref *spu-ram* a) (logand x #xFF) (aref *spu-ram* (+ a 1)) (logand (ash x -8) #xFF))))
  nil)

(defmacro rv-vol (r) `(sext 16 (sreg ,r)))
(defmacro rv-reg (r) `(* 8 (sreg ,r)))
(defmacro rv-mul (a v) `(ash (* ,a ,v) -15))

(defun spu-reverb (lin rin)
  "a 22050 Hz step of the reverb with input LIN RIN: *RV-OUTL* *RV-OUTR*"
  (declare (type s32 lin rin))
  (let* ((vwall (rv-vol #x1CE)) (viir (rv-vol #x1C4))
         (l (rv-mul lin (rv-vol #x1FC))) (r (rv-mul rin (rv-vol #x1FE)))
         (mlsame (rv-reg #x1D4)) (mrsame (rv-reg #x1D6)) (mldiff (rv-reg #x1E4)) (mrdiff (rv-reg #x1E6))
         (mlapf1 (rv-reg #x1F4)) (mrapf1 (rv-reg #x1F6)) (mlapf2 (rv-reg #x1F8)) (mrapf2 (rv-reg #x1FA))
         (dapf1 (rv-reg #x1C0)) (dapf2 (rv-reg #x1C2)) (vapf1 (rv-vol #x1D0)) (vapf2 (rv-vol #x1D2)))
    (declare (type s32 l r))
    ;; same side and different side reflections
    (rv-write mlsame (+ (rv-mul (- (+ l (rv-mul (rv-read (rv-reg #x1E0)) vwall)) (rv-read (- mlsame 2))) viir)
                        (rv-read (- mlsame 2))))
    (rv-write mrsame (+ (rv-mul (- (+ r (rv-mul (rv-read (rv-reg #x1E2)) vwall)) (rv-read (- mrsame 2))) viir)
                        (rv-read (- mrsame 2))))
    (rv-write mldiff (+ (rv-mul (- (+ l (rv-mul (rv-read (rv-reg #x1F2)) vwall)) (rv-read (- mldiff 2))) viir)
                        (rv-read (- mldiff 2))))
    (rv-write mrdiff (+ (rv-mul (- (+ r (rv-mul (rv-read (rv-reg #x1F0)) vwall)) (rv-read (- mrdiff 2))) viir)
                        (rv-read (- mrdiff 2))))
    ;; the combs
    (let ((lo (+ (rv-mul (rv-vol #x1C6) (rv-read (rv-reg #x1D8))) (rv-mul (rv-vol #x1C8) (rv-read (rv-reg #x1DC)))
                 (rv-mul (rv-vol #x1CA) (rv-read (rv-reg #x1E8))) (rv-mul (rv-vol #x1CC) (rv-read (rv-reg #x1EC)))))
          (ro (+ (rv-mul (rv-vol #x1C6) (rv-read (rv-reg #x1DA))) (rv-mul (rv-vol #x1C8) (rv-read (rv-reg #x1DE)))
                 (rv-mul (rv-vol #x1CA) (rv-read (rv-reg #x1EA))) (rv-mul (rv-vol #x1CC) (rv-read (rv-reg #x1EE))))))
      (declare (type s32 lo ro))
      ;; the all-pass filters
      (setq lo (- lo (rv-mul vapf1 (rv-read (- mlapf1 dapf1)))))
      (rv-write mlapf1 lo)
      (setq lo (+ (rv-mul lo vapf1) (rv-read (- mlapf1 dapf1))))
      (setq ro (- ro (rv-mul vapf1 (rv-read (- mrapf1 dapf1)))))
      (rv-write mrapf1 ro)
      (setq ro (+ (rv-mul ro vapf1) (rv-read (- mrapf1 dapf1))))
      (setq lo (- lo (rv-mul vapf2 (rv-read (- mlapf2 dapf2)))))
      (rv-write mlapf2 lo)
      (setq lo (+ (rv-mul lo vapf2) (rv-read (- mlapf2 dapf2))))
      (setq ro (- ro (rv-mul vapf2 (rv-read (- mrapf2 dapf2)))))
      (rv-write mrapf2 ro)
      (setq ro (+ (rv-mul ro vapf2) (rv-read (- mrapf2 dapf2))))
      (setq *rv-outl* (rv-mul (clamp16 lo) (rv-vol #x184)) *rv-outr* (rv-mul (clamp16 ro) (rv-vol #x186)))))
  ;; "BufferAddress = MAX(ESA, (BufferAddress+2) AND 7FFFEh)"
  (setq *rv-cur* (max (logand (* 8 (sreg #x1A2)) #x7FFFE) (logand (+ *rv-cur* 2) #x7FFFE)))
  nil)

(defun spu-out-frame (l r)
  "a 48 kHz stereo frame to the platform's block"
  (declare (type s32 l r))
  (when (= *audio-on* 1)
    (let ((ea (+ *spu-out-buf* (* 8 *spu-out-n*))))
      (mem-write 32 ea (f32-bits (/ (float l 1.0) 32768.0)))
      (mem-write 32 (+ ea 4) (f32-bits (/ (float r 1.0) 32768.0))))
    (setq *spu-out-n* (+ *spu-out-n* 1))
    (when (>= *spu-out-n* 256)
      (host-audio-block 0 *spu-out-buf* 2 #x3F800000)
      (host-audio-period *spu-periods*)
      (setq *spu-periods* (+ *spu-periods* 1) *spu-out-n* 0)))
  nil)

(defun spu-sample ()
  "one 44.1 kHz sample of every voice, mixed"
  (let ((attr (sreg #x1AA)) (suml 0) (sumr 0) (pmon (logior (sreg #x190) (ash (sreg #x192) 16)))
        (non (logior (sreg #x194) (ash (sreg #x196) 16))) (eon (logior (sreg #x198) (ash (sreg #x19A) 16)))
        (revl 0) (revr 0))
    (declare (type s32 suml sumr revl revr))
    (spu-noise-step)
    (dotimes (v 24)
      (let* ((pitch (vreg v 4))
             (step (if (and (> v 0) (logbitp v pmon))
                       (logand (ash (* (sext 16 pitch) (+ (aref *v-out* (- v 1)) #x8000)) -15) #xFFFF)
                       pitch))
             (c (aref *v-counter* v)) (i (min 27 (ash c -12))) (g (bit-field c 4 8)) (b (+ (* 32 v) i))
             (s (if (logbitp v non)
                    *spu-noise*
                    (+ (ash (* (aref *gauss* (- 255 g)) (aref *v-buf* b)) -15)
                       (ash (* (aref *gauss* (- 511 g)) (aref *v-buf* (+ b 1))) -15)
                       (ash (* (aref *gauss* (+ 256 g)) (aref *v-buf* (+ b 2))) -15)
                       (ash (* (aref *gauss* g) (aref *v-buf* (+ b 3))) -15))))
             (out (ash (* (clamp16 s) (aref *v-env* v)) -15)))
        (declare (type s32 s out))
        (setf (aref *v-out* v) out)
        (unless (= (aref *v-phase* v) 0)
          (let ((vl (ash (* out (vol-level (vreg v 0))) -15)) (vr (ash (* out (vol-level (vreg v 2))) -15)))
            (setq suml (+ suml vl) sumr (+ sumr vr))
            (when (logbitp v eon) (setq revl (+ revl vl) revr (+ revr vr)))))
        (v-envelope v)
        ;; the pitch counter: past sample 28 the next block
        (let ((nc (+ c (min step #x4000))))
          (loop while (>= nc (ash 28 12)) do
            (setq nc (- nc (ash 28 12)))
            (v-next-block v))
          (setf (aref *v-counter* v) nc))))
    ;; the CD input (ATTR.0) at AVOLL/AVOLR
    (let ((cl 0) (cr 0))
      (declare (type s32 cl cr))
      (unless (= *cd-rd* *cd-wr*)
        (setq cl (aref *cd-ring-l* *cd-rd*) cr (aref *cd-ring-r* *cd-rd*) *cd-rd* (wrap 14 (+ *cd-rd* 1))))
      (spu-capture-write 0 cl)
      (spu-capture-write #x400 cr)
      (spu-capture-write #x800 (aref *v-out* 1))
      (spu-capture-write #xC00 (aref *v-out* 3))
      (setq *spu-capture* (logand (+ *spu-capture* 1) #x1FF))
      (when (logbitp 0 attr)
        (let ((ql (ash (* cl (sext 16 (sreg #x1B0))) -15)) (qr (ash (* cr (sext 16 (sreg #x1B2))) -15)))
          (setq suml (+ suml ql) sumr (+ sumr qr))
          (when (logbitp 2 attr) (setq revl (+ revl ql) revr (+ revr qr))))))
    ;; the reverb at 22050 Hz: two samples' input averaged, its output held for two
    (setq *rv-inl* (+ *rv-inl* (clamp16 revl)) *rv-inr* (+ *rv-inr* (clamp16 revr)))
    (when (= *rv-phase* 1)
      (if (logbitp 7 attr)
          (spu-reverb (ash *rv-inl* -1) (ash *rv-inr* -1))
          (setq *rv-outl* 0 *rv-outr* 0))
      (setq *rv-inl* 0 *rv-inr* 0))
    (setq *rv-phase* (logxor *rv-phase* 1))
    (setq suml (+ suml *rv-outl*) sumr (+ sumr *rv-outr*))
    (let ((l (if (logbitp 14 attr) (clamp16 (ash (* (clamp16 suml) (vol-level (sreg #x180))) -15)) 0))
          (r (if (logbitp 14 attr) (clamp16 (ash (* (clamp16 sumr) (vol-level (sreg #x182))) -15)) 0)))
      ;; 44.1 kHz to 48 kHz: a frame each time 48000 steps of 44100 pass (nearest)
      (setq *spu-rs-acc* (+ *spu-rs-acc* 48000))
      (loop while (>= *spu-rs-acc* 44100) do
        (setq *spu-rs-acc* (- *spu-rs-acc* 44100))
        (spu-out-frame l r))))
  nil)

(defun spu-event ()
  "the samples due"
  (loop while (<= *spu-next* *now*) do
    (dotimes (k spu-batch) (spu-sample))
    (setq *spu-next* (+ *spu-next* (* spu-cycles spu-batch))))
  (sched-at ev-spu *spu-next*))

;;; ---- the registers -------------------------------------------------------------------------

(defun spu-key-on (bits)
  (declare (type u32 bits))
  (dotimes (v 24)
    (when (logbitp v bits)
      (setf (aref *v-addr* v) (logand (* 8 (vreg v 6)) #x7FFF8)
            (aref *v-repeat* v) (logand (* 8 (vreg v 6)) #x7FFF8)
            (aref *v-counter* v) 0 (aref *v-env* v) 0 (aref *v-envctr* v) 0 (aref *v-phase* v) 1
            (aref *v-prev1* v) 0 (aref *v-prev2* v) 0)
      (dotimes (k 32) (setf (aref *v-buf* (+ (* 32 v) k)) 0))
      (setq *spu-endx* (logand *spu-endx* (lognot (ash 1 v))))
      (v-decode v)))
  nil)

(defun spu-key-off (bits)
  (declare (type u32 bits))
  (dotimes (v 24)
    (when (and (logbitp v bits) (/= (aref *v-phase* v) 0))
      (setf (aref *v-phase* v) 4 (aref *v-envctr* v) 0)))
  nil)

(defun spu-ram-write (h)
  "a halfword to SPU RAM at the transfer address"
  (declare (type u16 h))
  (let ((a *spu-tsa*))
    (setf (aref *spu-ram* a) (logand h #xFF) (aref *spu-ram* (logior a 1)) (ash h -8))
    (spu-irq-check a)
    (setq *spu-tsa* (logand (+ a 2) #x7FFFE)))
  nil)

(defun spu-ram-read ()
  (let* ((a *spu-tsa*) (h (logior (aref *spu-ram* a) (ash (aref *spu-ram* (logior a 1)) 8))))
    (spu-irq-check a)
    (setq *spu-tsa* (logand (+ a 2) #x7FFFE))
    h))

(defun spu-dma-write (w)
  (declare (type u32 w))
  (spu-ram-write (logand w #xFFFF))
  (spu-ram-write (ash w -16)))

(defun spu-dma-read ()
  (logior (spu-ram-read) (ash (spu-ram-read) 16)))

(defun spu-read16 (o)
  "the SPU register at offset O (C00h-FFFh from 1F801000h)"
  (declare (type u32 o))
  (let ((r (- o #xC00)))
    (cond ((and (< r #x180) (= (logand r 15) #xC)) (logand (aref *v-env* (ash r -4)) #xFFFF))   ; ENVX
          ((and (< r #x180) (= (logand r 15) #xE)) (ash (aref *v-repeat* (ash r -4)) -3))        ; LSAX
          ((= r #x19C) (logand *spu-endx* #xFFFF))
          ((= r #x19E) (ash *spu-endx* -16))
          ((= r #x1AE)                                  ; STATX
           (let* ((attr (sreg #x1AA)) (mode (bit-field attr 4 2)))
             (logior (logand attr #x3F) (ash *spu-stat-irq* 6) (if (>= *spu-capture* #x100) #x800 0)
                     (if (>= mode 2) #x80 0) (if (= mode 2) #x100 0) (if (= mode 3) #x200 0))))
          ((= r #x1A6) (sreg #x1A6))
          ((and (>= r #x200) (< r #x260))               ; current voice volumes
           (let ((v (ash (- r #x200) -2)))
             (logand (vol-level (vreg v (if (logbitp 1 r) 2 0))) #xFFFF)))
          (t (aref *spu-reg* (ash (logand r #x3FF) -1))))))

(defun spu-write16 (o h)
  (declare (type u32 o) (type u16 h))
  (spu-event)
  (let ((r (- o #xC00)))
    (setf (aref *spu-reg* (ash (logand r #x3FF) -1)) h)
    (cond ((and (< r #x180) (= (logand r 15) #xE))
           (setf (aref *v-repeat* (ash r -4)) (logand (* 8 h) #x7FFF8)))
          ((and (< r #x180) (= (logand r 15) #xC))
           (setf (aref *v-env* (ash r -4)) (sext 16 h)))
          ((= r #x188) (spu-key-on h))
          ((= r #x18A) (spu-key-on (ash h 16)))
          ((= r #x18C) (spu-key-off h))
          ((= r #x18E) (spu-key-off (ash h 16)))
          ((= r #x1A6) (setq *spu-tsa* (logand (* 8 h) #x7FFF8)))
          ((= r #x1A8) (spu-ram-write h))
          ((= r #x1A2) (setq *rv-cur* (logand (* 8 h) #x7FFFE)))
          ((= r #x1AA) (unless (logbitp 6 h) (setq *spu-stat-irq* 0)))
          (t nil)))
  nil)

;;; ---- CD audio ------------------------------------------------------------------------------

(defun cd-atv (l r side)
  "the CD's volume matrix (ATV0-ATV3, 80h = 1): left (SIDE 0) or right output from L R"
  (declare (type s32 l r) (type u8 side))
  (if (= side 0)
      (ash (+ (* l *cd-atv0*) (* r *cd-atv3*)) -7)
      (ash (+ (* r *cd-atv2*) (* l *cd-atv1*)) -7)))

(defun cdda-sector (ea)
  "a CD-DA sector (588 stereo samples, little-endian) to the CD audio input"
  (declare (type u32 ea))
  (dotimes (i 588)
    (let ((l (sext 16 (logior (mem-read 8 (+ ea (* 4 i))) (ash (mem-read 8 (+ ea (* 4 i) 1)) 8))))
          (r (sext 16 (logior (mem-read 8 (+ ea (* 4 i) 2)) (ash (mem-read 8 (+ ea (* 4 i) 3)) 8)))))
      (cd-ring-push (cd-atv l r 0) (cd-atv l r 1))))
  nil)

;; XA-ADPCM ([PSXSPX] "CDROM XA Audio ADPCM Compression" in "CDROM
;; Format"): a Form 2 sector of 18 groups of 128 bytes (16 header bytes,
;; 112 of data), each 8 sound units of 28 4-bit samples (or 4 of 8-bit),
;; mono or stereo, at 37800 or 18900 Hz (coding info, subheader byte 3);
;; decode_28_nibbles with the four XA filters, "13..15 = Reserved/Same as
;; 9". To 44.1 kHz by the "25-point Zigzag Interpolation": the samples into
;; a ring of 32, every six of them seven outputs through Table1..Table7;
;; 18900 Hz samples go in twice (approximate: the hardware's zigzag differs
;; at that rate, "spread across about fifty 44100Hz samples").
(declaim (type (simple-array (signed-byte 32) (4)) *xa-prev*)
         (type (simple-array (signed-byte 16) (4032)) *xa-l* *xa-r*)
         (type (simple-array (signed-byte 32) (64)) *xa-ring*)
         (type (simple-array (signed-byte 32) (203)) *zigzag*)
         (type u32 *xa-p* *xa-six*))
(defparameter *xa-prev* (make-array 4 :element-type '(signed-byte 32) :initial-element 0))
(defparameter *xa-l* (make-array 4032 :element-type '(signed-byte 16) :initial-element 0))
(defparameter *xa-r* (make-array 4032 :element-type '(signed-byte 16) :initial-element 0))
(defparameter *xa-ring* (make-array 64 :element-type '(signed-byte 32) :initial-element 0))  ; left 0-31, right 32-63
(defparameter *xa-p* 0)
(defparameter *xa-six* 6)
;; Table1..Table7 of [PSXSPX], 29 factors each (index 1-29)
(defparameter *zigzag*
  (make-array 203 :element-type '(signed-byte 32) :initial-contents '(
   0 0 0 0 0 -2 10 -34 65 -84 52 9 -266 1024 -2680 9036 26516 -6016 3021 -1571 848 -365 107 10 -16 17 -8 3 -1
   0 0 0 -2 0 3 -19 60 -75 162 -227 306 -67 -615 3229 29883 -4532 2488 -1471 882 -424 166 -27 5 6 -8 3 -1 0
   0 0 -1 3 -2 -5 31 -74 179 -402 689 -926 1272 -1446 31033 -1446 1272 -926 689 -402 179 -74 31 -5 -2 3 -1 0 0
   0 -1 3 -8 6 5 -27 166 -424 882 -1471 2488 -4532 29883 3229 -615 -67 306 -227 162 -75 60 -19 3 0 -2 0 0 0
   -1 3 -8 17 -16 10 107 -365 848 -1571 3021 -6016 26516 9036 -2680 1024 -266 9 52 -84 65 -34 10 -1 0 1 0 0 0
   2 -8 16 -35 43 26 -235 635 -1352 2810 -5882 21472 15367 -4681 2062 -839 347 -68 -23 70 -35 17 -5 0 0 0 0 0 0
   -5 17 -35 70 -23 -68 347 -839 2062 -4681 15367 21472 -5882 2810 -1352 635 -235 26 43 -35 16 -8 2 0 0 0 0 0 0
  )))

(defun xa-zigzag (k ch)
  "ZigZagInterpolate(p, Table K+1) of channel CH's ring"
  (declare (type u32 k ch))
  (let ((sum 0))
    (declare (type s64 sum))
    (loop for i from 1 to 29 do
      (setq sum (+ sum (truncate (* (aref *xa-ring* (+ (* 32 ch) (logand (- *xa-p* i) 31)))
                                    (aref *zigzag* (+ (* 29 k) (- i 1))))
                                 #x8000))))
    (clamp16 sum)))

(defun xa-out37800 (l r)
  "a 37800 Hz sample pair into the rings; every sixth, seven 44.1 kHz pairs out"
  (declare (type s32 l r))
  (setf (aref *xa-ring* (logand *xa-p* 31)) l (aref *xa-ring* (+ 32 (logand *xa-p* 31))) r)
  (setq *xa-p* (wrap 32 (+ *xa-p* 1)) *xa-six* (- *xa-six* 1))
  (when (= *xa-six* 0)
    (setq *xa-six* 6)
    (dotimes (k 7)
      (let ((ol (xa-zigzag k 0)) (or2 (xa-zigzag k 1)))
        (cd-ring-push (cd-atv ol or2 0) (cd-atv ol or2 1)))))
  nil)

(defun xa-sector (ea)
  "an XA-ADPCM sector (raw, at EA) to the CD audio input"
  (declare (type u32 ea))
  (let* ((ci (mem-read 8 (+ ea 19))) (stereo (logbitp 0 ci)) (half (logbitp 2 ci)) (bits8 (logbitp 4 ci))
         (nl 0) (nr 0))
    (declare (type u32 nl nr))
    (dotimes (g 18)
      (let ((grp (+ ea 24 (* g 128))))
        (dotimes (u (if bits8 4 8))
          (let* ((hdr (mem-read 8 (+ grp 4 u))) (sh (logand hdr 15)) (shift (if (> sh 12) 9 sh))
                 (filter (logand (ash hdr -4) 3))
                 (ch (if stereo (logand u 1) 0))
                 (p1 (aref *xa-prev* (* 2 ch))) (p2 (aref *xa-prev* (+ 1 (* 2 ch)))))
            (declare (type s32 p1 p2))
            (dotimes (i 28)
              (let* ((d (if bits8
                            (sext 8 (mem-read 8 (+ grp 16 u (* 4 i))))
                            (sext 4 (logand (ash (mem-read 8 (+ grp 16 (ash u -1) (* 4 i))) (if (logbitp 0 u) -4 0)) 15))))
                     (s (ash (* d (if bits8 256 4096)) (- shift)))
                     (x (clamp16 (+ s (ash (+ (* p1 (adpcm-pos filter)) (* p2 (adpcm-neg filter)) 32) -6)))))
                (declare (type s32 d s x))
                (setq p2 p1 p1 x)
                (if (and stereo (= ch 1))
                    (progn (setf (aref *xa-r* nr) x) (setq nr (+ nr 1)))
                    (progn (setf (aref *xa-l* nl) x) (setq nl (+ nl 1))))))
            (setf (aref *xa-prev* (* 2 ch)) p1 (aref *xa-prev* (+ 1 (* 2 ch))) p2)))))
    (dotimes (i nl)
      (let ((l (aref *xa-l* i)) (r (if stereo (aref *xa-r* (min i (max 1 nr))) (aref *xa-l* i))))
        (dotimes (k (if half 2 1))
          (xa-out37800 l r)))))
  nil)
