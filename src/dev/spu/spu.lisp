;;;; spu.lisp - the voices of the PlayStation sound chips: ADPCM blocks, Gaussian interpolation, ADSR, pitch, noise; a bank of 24.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "Sound Processing Unit (SPU)". The PS1's SPU has one bank of 24
;;;; voices; each core of the PS2's SPU2 has one, with the same voice. What a
;;;; voice does is here, once; the chip (src/sys/ps1/spu.lisp, src/dev/spu2)
;;;; keeps its registers, its sound RAM, its interrupt address and its mix,
;;;; and gives the voice what it reads there:
;;;;
;;;; - A voice plays SPU-ADPCM: 16-byte blocks of 28 samples, a shift and
;;;;   filter byte, a flag byte, then 4-bit samples ("SPU ADPCM Samples").
;;;;   The chip copies the block at the voice's address into SPUV-BLOCK and
;;;;   calls SPUV-DECODE: the 28 samples through the filter, the last 3 of
;;;;   the block before kept in front of them; the flag "Loop Start" makes
;;;;   the block's address the voice's repeat address.
;;;; - Leaving a block (SPUV-NEXT-ADDRESS, "Flag Bits"): "Loop End" sets
;;;;   the voice's bit of ENDX and takes the repeat address, and without
;;;;   "Loop Repeat" the voice is released with its envelope at 0; else the
;;;;   next block. An address is in the chip's own units: its step and its
;;;;   mask are the chip's.
;;;; - The pitch counter (SPUV-STEP, SPUV-ADVANCE): 1000h is the chip's
;;;;   sample rate, a step is at most 4000h, 12 fraction bits; with pitch
;;;;   modulation the step is scaled by the output of the voice before
;;;;   ("Pitch Modulation Enable Flags").
;;;; - A sample (SPUV-SAMPLE): four decoded samples through the Gaussian
;;;;   table ("4-Point Gaussian Interpolation"), or the noise generator's
;;;;   level, times the envelope.
;;;; - The ADSR envelope (SPUV-ENVELOPE, "Envelope Operation depending on
;;;;   Shift/Step/Mode/Direction"): attack to 7FFFh, decay to the sustain
;;;;   level, sustain, release to 0, each linear or exponential by the
;;;;   voice's two ADSR registers.
;;;; - The noise generator, one a bank (SPUV-NOISE-STEP, "SPU Noise
;;;;   Generator").
;;;; - A volume register's level (SPU-VOLUME-LEVEL): the fixed mode; a
;;;;   sweep is taken at its target end (approximate).
;;;;
;;;; Per sample and voice the chip calls SPUV-STEP, SPUV-SAMPLE, mixes the
;;;; output, then SPUV-ENVELOPE and SPUV-ADVANCE, and at a block's end
;;;; SPUV-NEXT-ADDRESS, its own read of the block, SPUV-DECODE.

(in-package :dev.spu)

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

(defstruct (spu-voices (:conc-name spuv-))
  (addr (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (24)))
  (repeat (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (24)))
  (counter (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (24)))
  (envctr (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (24)))
  (flags (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (24)))
  (env (make-array 24 :element-type '(signed-byte 32) :initial-element 0) :type (simple-array (signed-byte 32) (24)))
  (prev1 (make-array 24 :element-type '(signed-byte 32) :initial-element 0) :type (simple-array (signed-byte 32) (24)))
  (prev2 (make-array 24 :element-type '(signed-byte 32) :initial-element 0) :type (simple-array (signed-byte 32) (24)))
  (out (make-array 24 :element-type '(signed-byte 32) :initial-element 0) :type (simple-array (signed-byte 32) (24)))
  ;; 0 off, 1 attack, 2 decay, 3 sustain, 4 release
  (phase (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0) :type (simple-array (unsigned-byte 8) (24)))
  ;; each voice's decoded block: 3 samples of the block before, then its 28
  (buf (make-array 768 :element-type '(signed-byte 16) :initial-element 0) :type (simple-array (signed-byte 16) (768)))
  ;; the block the chip read for SPUV-DECODE
  (block (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0) :type (simple-array (unsigned-byte 8) (16)))
  (endx 0 :type u32)                      ; the voices that met "Loop End", a bit each
  (noise 1 :type s32)                     ; the noise generator's level
  (noise-timer 0 :type u32))

(defmacro clamp16 (x)
  (let ((s (gensym "X")))
    `(let ((,s ,x)) (cond ((< ,s -32768) -32768) ((> ,s 32767) 32767) (t ,s)))))

(defun spuv-reset (b)
  "the bank at the chip's reset: every voice off, its envelope 0, ENDX 0, the noise generator at its start"
  (declare (type spu-voices b))
  (dotimes (v 24) (setf (aref (spuv-phase b) v) 0 (aref (spuv-env b) v) 0))
  (setf (spuv-endx b) 0 (spuv-noise b) 1 (spuv-noise-timer b) 0)
  nil)

;;; ---- ADPCM -------------------------------------------------------------------------------

(defun adpcm-pos (f) (declare (type u32 f)) (case f (0 0) (1 60) (2 115) (3 98) (t 122)))
(defun adpcm-neg (f) (declare (type u32 f)) (case f (0 0) (1 0) (2 -52) (3 -55) (t -60)))

(defun spuv-decode (b v a)
  "the block in SPUV-BLOCK, read at the chip's address A, into voice V's buffer (the last 3 samples kept before it)"
  (declare (type spu-voices b) (type u8 v) (type u32 a))
  (let* ((o (* 32 v)) (blk (spuv-block b)) (buf (spuv-buf b))
         (hdr (aref blk 0)) (shift (logand hdr 15)) (filter (logand (ash hdr -4) 7))
         (shift2 (if (> shift 12) 9 shift))
         (p1 (aref (spuv-prev1 b) v)) (p2 (aref (spuv-prev2 b) v)))
    (declare (type s32 p1 p2))
    (setf (aref (spuv-flags b) v) (aref blk 1))
    (dotimes (k 3) (setf (aref buf (+ o k)) (aref buf (+ o 28 k))))
    (dotimes (i 28)
      (let* ((byte (aref blk (+ 2 (ash i -1))))
             (nib (if (logbitp 0 i) (ash byte -4) (logand byte 15)))
             (s (* (sext 4 nib) (ash 1 (- 12 shift2))))
             (x (clamp16 (+ s (ash (+ (* p1 (adpcm-pos filter)) (* p2 (adpcm-neg filter)) 32) -6)))))
        (declare (type s32 s x))
        (setf (aref buf (+ o 3 i)) x)
        (setq p2 p1 p1 x)))
    (setf (aref (spuv-prev1 b) v) p1 (aref (spuv-prev2 b) v) p2)
    ;; "Loop Start: Copy current address to [1F801C0Eh+N*10h]"
    (when (logbitp 2 (aref (spuv-flags b) v))
      (setf (aref (spuv-repeat b) v) a)))
  nil)

(defun spuv-next-address (b v step mask)
  "voice V leaves its block: \"Loop End\" jumps to the repeat address (and without \"Loop Repeat\" releases, the
   envelope at zero), else the next block, STEP on in the chip's units within MASK"
  (declare (type spu-voices b) (type u8 v) (type u32 step mask))
  (let ((f (aref (spuv-flags b) v)))
    (if (logbitp 0 f)
        (progn
          (setf (spuv-endx b) (logior (spuv-endx b) (ash 1 v)))
          (setf (aref (spuv-addr b) v) (aref (spuv-repeat b) v))
          (unless (logbitp 1 f)
            (setf (aref (spuv-phase b) v) 4 (aref (spuv-env b) v) 0)))
        (setf (aref (spuv-addr b) v) (logand (+ (aref (spuv-addr b) v) step) mask))))
  nil)

;;; ---- envelopes ----------------------------------------------------------------------------
(defun env-step (level counter exp decr shift step)
  "one sample's step of an envelope at LEVEL with its COUNTER, by [PSXSPX]'s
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

(defun spuv-envelope (b v a1 a2)
  "voice V's ADSR, a sample, by its registers ADSR1 (A1) and ADSR2 (A2)"
  (declare (type spu-voices b) (type u8 v) (type u16 a1 a2))
  (let* ((ph (aref (spuv-phase b) v)) (lv (aref (spuv-env b) v))
         (r 0))
    (declare (type u64 r))
    (case ph
      (1 (setq r (env-step lv (aref (spuv-envctr b) v) (bit-at a1 15) 0 (bit-field a1 10 5) (bit-field a1 8 2))))
      (2 (setq r (env-step lv (aref (spuv-envctr b) v) 1 1 (bit-field a1 4 4) 0)))
      (3 (setq r (env-step lv (aref (spuv-envctr b) v) (bit-at a2 15) (bit-at a2 14) (bit-field a2 8 5) (bit-field a2 6 2))))
      (4 (setq r (env-step lv (aref (spuv-envctr b) v) (bit-at a2 5) 1 (bit-field a2 0 5) 0)))
      (t (return-from spuv-envelope nil)))
    (let ((l (sext 16 (logand r #xFFFF))))
      (setf (aref (spuv-env b) v) l (aref (spuv-envctr b) v) (logand (ash r -16) #xFFFF))
      (cond ((and (= ph 1) (>= l #x7FFF)) (setf (aref (spuv-phase b) v) 2 (aref (spuv-envctr b) v) 0))
            ((and (= ph 2) (<= l (* (+ (logand a1 15) 1) #x800))) (setf (aref (spuv-phase b) v) 3 (aref (spuv-envctr b) v) 0))
            ((and (= ph 4) (<= l 0)) (setf (aref (spuv-env b) v) 0 (aref (spuv-phase b) v) 0)))))
  nil)

(defun spu-volume-level (r)
  "a volume register: direct mode's level (bit 15 0: the value * 2); a sweep's target end (approximate)"
  (declare (type u16 r))
  (if (logbitp 15 r)
      (if (logbitp 13 r) 0 #x7FFF)
      (* 2 (sext 15 (logand r #x7FFF)))))

;;; ---- a sample ------------------------------------------------------------------------------

(defun spuv-noise-step (b nshift nstep)
  "the noise generator a sample on, by the chip's noise clock: its shift NSHIFT and its step NSTEP (4 to 7)"
  (declare (type spu-voices b) (type u32 nshift nstep))
  (let* ((tm (- (sext 32 (spuv-noise-timer b)) nstep))
         (n (spuv-noise b))
         (parity (logxor (bit-at n 15) (bit-at n 12) (bit-at n 11) (bit-at n 10) 1)))
    (declare (type s32 tm))
    (when (< tm 0)
      (setf (spuv-noise b) (sext 16 (wrap 16 (+ (* n 2) parity))))
      (setq tm (+ tm (ash #x20000 (- nshift))))
      (when (< tm 0) (setq tm (+ tm (ash #x20000 (- nshift))))))
    (setf (spuv-noise-timer b) (wrap 32 tm)))
  nil)

(defun spuv-step (b v pitch modulated)
  "voice V's step this sample from its PITCH register: with MODULATED 1 (never voice 0), scaled by the output of the
   voice before"
  (declare (type spu-voices b) (type u8 v) (type u16 pitch) (type u32 modulated))
  (if (= modulated 1)
      (logand (ash (* (sext 16 pitch) (+ (aref (spuv-out b) (- v 1)) #x8000)) -15) #xFFFF)
      pitch))

(defun spuv-sample (b v noise)
  "voice V's output this sample: its four samples at the pitch counter through the Gaussian table, or with NOISE 1
   the noise generator's level, times its envelope; kept in SPUV-OUT"
  (declare (type spu-voices b) (type u8 v) (type u32 noise))
  (let* ((c (aref (spuv-counter b) v)) (i (min 27 (ash c -12))) (g (bit-field c 4 8)) (o (+ (* 32 v) i))
         (buf (spuv-buf b))
         (s (if (= noise 1)
                (spuv-noise b)
                (+ (ash (* (aref *gauss* (- 255 g)) (aref buf o)) -15)
                   (ash (* (aref *gauss* (- 511 g)) (aref buf (+ o 1))) -15)
                   (ash (* (aref *gauss* (+ 256 g)) (aref buf (+ o 2))) -15)
                   (ash (* (aref *gauss* g) (aref buf (+ o 3))) -15))))
         (out (ash (* (clamp16 s) (aref (spuv-env b) v)) -15)))
    (declare (type s32 s out))
    (setf (aref (spuv-out b) v) out)
    out))

(defun spuv-advance (b v step)
  "voice V's pitch counter STEP on (4000h at most) -> 1 when it left its block: the chip then gives the next one
   (SPUV-NEXT-ADDRESS, SPUV-DECODE)"
  (declare (type spu-voices b) (type u8 v) (type u32 step))
  (let ((nc (+ (aref (spuv-counter b) v) (min step #x4000))))
    (declare (type u32 nc))
    (if (>= nc (ash 28 12))
        (progn (setf (aref (spuv-counter b) v) (- nc (ash 28 12))) 1)
        (progn (setf (aref (spuv-counter b) v) nc) 0))))

;;; ---- keys ----------------------------------------------------------------------------------

(defun spuv-key-on (b v start)
  "voice V keyed on at the chip's address START: attack from 0; the chip then gives its first block"
  (declare (type spu-voices b) (type u8 v) (type u32 start))
  (setf (aref (spuv-addr b) v) start
        (aref (spuv-repeat b) v) start
        (aref (spuv-counter b) v) 0 (aref (spuv-env b) v) 0 (aref (spuv-envctr b) v) 0 (aref (spuv-phase b) v) 1
        (aref (spuv-prev1 b) v) 0 (aref (spuv-prev2 b) v) 0)
  (dotimes (k 32) (setf (aref (spuv-buf b) (+ (* 32 v) k)) 0))
  (setf (spuv-endx b) (logand (spuv-endx b) (lognot (ash 1 v))))
  nil)

(defun spuv-key-off (b v)
  "voice V keyed off: released, unless it is off"
  (declare (type spu-voices b) (type u8 v))
  (unless (= (aref (spuv-phase b) v) 0)
    (setf (aref (spuv-phase b) v) 4 (aref (spuv-envctr b) v) 0))
  nil)
