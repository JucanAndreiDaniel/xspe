;;;; spu.lisp - tests of the sound chips' voices: ADPCM blocks, the flags, the Gaussian interpolation, the envelope, pitch, noise.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A bank of the test's own, its blocks given by the test. Each value is
;;;; worked by hand from [PSXSPX]'s formulas, the arithmetic in the comment
;;;; beside it: "SPU ADPCM Samples" (the five filters, the shift, a shift
;;;; above 12 taken as 9, the clamp), "Flag Bits" (loop start, loop end with
;;;; and without repeat), "4-Point Gaussian Interpolation", "Envelope
;;;; Operation depending on Shift/Step/Mode/Direction", "Pitch Modulation
;;;; Enable Flags", "SPU Noise Generator", "Volume and ADSR Generator".
;;;; tests/sys/ps1/spuvoice.lisp pins every sample of a longer run.

(in-package :dev.spu)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defvar *b* (make-spu-voices))

(defun give (v a header flags &rest bytes)
  "a block read at address A for voice V: its header and flag bytes, then data bytes (the last repeated to 14)"
  (let ((blk (spuv-block *b*)))
    (setf (aref blk 0) header (aref blk 1) flags)
    (dotimes (k 14) (setf (aref blk (+ 2 k)) (nth (min k (- (length bytes) 1)) bytes)))
    (spuv-decode *b* v a)))
(defun buf (v n) "voice V's first N decoded samples" (loop for k below n collect (aref (spuv-buf *b*) (+ (* 32 v) 3 k))))
(defun state (v) (list (aref (spuv-phase *b*) v) (aref (spuv-env *b*) v)))

(defun spu-main ()
  (spuv-reset *b*)
  ;; ---- ADPCM: sample = nibble << (12 - shift) + (old * pos + older * neg + 32) >> 6
  (spuv-key-on *b* 0 #x1000)
  (give 0 #x1000 #x00 0 #x87)
  (check "filter 0, shift 0: nibbles 7 and -8 are 7000h and -8000h" (buf 0 4) '(#x7000 #x-8000 #x7000 #x-8000))
  (spuv-key-on *b* 0 #x1000)
  (give 0 #x1000 #x14 0 #x04 #x00)
  ;; 4 << 8 = 1024; (1024 * 60 + 32) >> 6 = 960; (960 * 60 + 32) >> 6 = 900
  (check "filter 1 (60, 0), shift 4: 1024, then its echo 960, 900" (buf 0 3) '(1024 960 900))
  (spuv-key-on *b* 0 #x1000)
  (give 0 #x1000 #x24 0 #x04 #x00)
  ;; (1024 * 115 + 32) >> 6 = 1840; (1840 * 115 - 1024 * 52 + 32) >> 6 = 2474
  (check "filter 2 (115, -52)" (buf 0 3) '(1024 1840 2474))
  (spuv-key-on *b* 0 #x1000)
  (give 0 #x1000 #x34 0 #x04 #x00)
  ;; (1024 * 98 + 32) >> 6 = 1568; (1568 * 98 - 1024 * 55 + 32) >> 6 = 1521
  (check "filter 3 (98, -55)" (buf 0 3) '(1024 1568 1521))
  (spuv-key-on *b* 0 #x1000)
  (give 0 #x1000 #x44 0 #x04 #x00)
  ;; (1024 * 122 + 32) >> 6 = 1952; (1952 * 122 - 1024 * 60 + 32) >> 6 = 2761
  (check "filter 4 (122, -60)" (buf 0 3) '(1024 1952 2761))
  (spuv-key-on *b* 0 #x1000)
  (give 0 #x1000 #x0D 0 #x11)
  (check "a shift above 12 is 9: nibble 1 is 8" (buf 0 2) '(8 8))
  (spuv-key-on *b* 0 #x1000)
  (give 0 #x1000 #x10 0 #x77)
  ;; 7000h + (7000h * 60 + 32) >> 6 = 28672 + 26880 = 55552: clamped
  (check "the sum is clamped to 16 bits" (buf 0 3) '(#x7000 #x7FFF #x7FFF))
  (give 0 #x1010 #x1C 0 #x00)
  ;; the block before ended at 7FFFh twice: (32767 * 60 + 32) >> 6 = 30719
  (check "the filter goes on across blocks; the last three samples of the block before stay in front"
         (list (buf 0 1) (loop for k below 3 collect (aref (spuv-buf *b*) k))) '((30719) (#x7FFF #x7FFF #x7FFF)))
  ;; ---- the flags
  (spuv-key-on *b* 1 #x2000)
  (give 1 #x2000 0 0 0)
  (check "keyed on: the repeat address is the start, ENDX's bit clear" (list (aref (spuv-repeat *b*) 1) (spuv-endx *b*)) '(#x2000 0))
  (spuv-next-address *b* 1 16 #x7FFFF)
  (check "no flag: the next block, 16 on" (aref (spuv-addr *b*) 1) #x2010)
  (give 1 #x2010 0 4 0)
  (check "loop start: the block's address is the repeat address" (aref (spuv-repeat *b*) 1) #x2010)
  (spuv-next-address *b* 1 16 #x7FFFF)
  (give 1 #x2020 0 3 0)
  (setf (aref (spuv-env *b*) 1) #x1234)
  (spuv-next-address *b* 1 16 #x7FFFF)
  (check "loop end with repeat: to the repeat address, ENDX's bit, the envelope goes on"
         (list (aref (spuv-addr *b*) 1) (spuv-endx *b*) (state 1)) '(#x2010 2 (1 #x1234)))
  (give 1 #x2010 0 1 0)
  (spuv-next-address *b* 1 16 #x7FFFF)
  (check "loop end without repeat: released, the envelope 0" (list (aref (spuv-addr *b*) 1) (state 1)) '(#x2010 (4 0)))
  (setf (aref (spuv-addr *b*) 1) #x7FFF0)
  (give 1 #x7FFF0 0 0 0)
  (spuv-next-address *b* 1 16 #x7FFFF)
  (check "the address wraps in the chip's mask" (aref (spuv-addr *b*) 1) 0)
  (setf (aref (spuv-addr *b*) 1) #xFFFF8)
  (spuv-next-address *b* 1 8 #xFFFFF)
  (check "another chip's step and mask: 8 on in 20 bits" (aref (spuv-addr *b*) 1) 0)
  (spuv-key-on *b* 1 #x3000)
  (check "keyed on again: ENDX's bit clear" (spuv-endx *b*) 0)
  ;; ---- the Gaussian interpolation and the envelope's product
  (spuv-key-on *b* 2 #x1000)
  (give 2 #x1000 #x00 0 #x44)                ; every sample 4000h
  (setf (aref (spuv-env *b*) 2) #x7FFF (aref (spuv-counter *b*) 2) #x3000)
  ;; 4000h * (4807 + 22963 + 4871 - 1) >> 15, term by term: 2403 + 11481 + 2435 - 1 = 16318; * 7FFFh >> 15 = 16317
  (check "four samples of 4000h through the table's taps 4807, 22963, 4871, -1; times the envelope" (spuv-sample *b* 2 0) 16317)
  (setf (aref (spuv-counter *b*) 2) 0)
  ;; the three samples before the block are 0: only the newest tap, -1 * 4000h >> 15 = -1; * 7FFFh >> 15 = -1
  (check "at the block's start only the newest tap holds a sample" (spuv-sample *b* 2 0) -1)
  (setf (aref (spuv-env *b*) 2) #x4000 (aref (spuv-counter *b*) 2) #x3000)
  (check "half the envelope: 16318 * 4000h >> 15" (list (spuv-sample *b* 2 0) (aref (spuv-out *b*) 2)) '(8159 8159))
  (setf (spuv-noise *b*) -32768)
  (check "noise in place of the samples: the generator's level, times the envelope" (spuv-sample *b* 2 1) -16384)
  ;; ---- the pitch counter
  (setf (aref (spuv-counter *b*) 2) 0)
  (check "pitch 1000h: the block's 28 samples last 28 steps"
         (loop for k below 28 collect (spuv-advance *b* 2 #x1000)) (append (make-list 27 :initial-element 0) '(1)))
  (check "and the counter starts the next block at 0" (aref (spuv-counter *b*) 2) 0)
  (check "a step above 4000h is 4000h: 7 steps a block"
         (loop for k below 7 collect (spuv-advance *b* 2 #xFFFF)) '(0 0 0 0 0 0 1))
  (check "pitch 1800h: the fraction is kept across the block" 
         (list (loop for k below 19 sum (spuv-advance *b* 2 #x1800)) (aref (spuv-counter *b*) 2)) '(1 #x800))
  (setf (aref (spuv-out *b*) 1) #x4000)
  ;; 1000h * (4000h + 8000h) >> 15 = 1800h
  (check "pitch modulation: the step scaled by the voice before" (list (spuv-step *b* 2 #x1000 1) (spuv-step *b* 2 #x1000 0))
         '(#x1800 #x1000))
  (setf (aref (spuv-out *b*) 1) -32768)
  (check "the voice before at -8000h: step 0" (spuv-step *b* 2 #x1000 1) 0)
  ;; ---- the envelope
  (spuv-key-on *b* 3 #x1000)
  (check "keyed on: attack from 0" (state 3) '(1 0))
  ;; linear attack, shift 0, step 0: + 7 << 11 = 3800h a sample
  (check "linear attack at its fastest: 3800h, 7000h, then 7FFFh and decay"
         (loop for k below 3 do (spuv-envelope *b* 3 #x000F #x0000) collect (state 3)) '((1 #x3800) (1 #x7000) (2 #x7FFF)))
  ;; exponential decay, shift 0: -8 << 11 = -4000h, times the level >> 15: 7FFFh - 4000h = 3FFFh, at the sustain level
  ;; of register value Fh, 8000h, already
  (spuv-envelope *b* 3 #x000F #x0000)
  (check "exponential decay: a step of the level's half; at the sustain level, sustain" (state 3) '(3 #x3FFF))
  ;; sustain, linear increase, shift 0, step 0: + 3800h
  (spuv-envelope *b* 3 #x000F #x0000)
  (check "sustain, linear increase" (state 3) '(3 #x77FF))
  ;; sustain, linear decrease, shift 2, step 3: (3 - 8) << 9 = -A00h
  (spuv-envelope *b* 3 #x000F #x42C0)
  (check "sustain, linear decrease, shift 2, step 3: - A00h" (state 3) '(3 #x6DFF))
  ;; sustain, exponential increase above 6000h, shift 0: the step a quarter, 7 << 9 = E00h
  (spuv-envelope *b* 3 #x000F #x8000)
  (check "sustain, exponential increase above 6000h: a quarter of the step" (state 3) '(3 #x7BFF))
  (spuv-key-off *b* 3)
  (check "keyed off: release" (state 3) '(4 #x7BFF))
  ;; linear release, shift 0: - 4000h a sample
  (check "linear release at its fastest: - 4000h a sample, off at 0"
         (loop for k below 2 do (spuv-envelope *b* 3 #x000F #x0000) collect (state 3)) '((4 #x3BFF) (0 0)))
  (spuv-envelope *b* 3 #x000F #x0000)
  (check "a voice that is off has no envelope step" (state 3) '(0 0))
  (spuv-key-off *b* 3)
  (check "key off of a voice that is off: still off" (state 3) '(0 0))
  ;; a slow rate: shift 12 counts 4000h a sample, a step every second sample
  (spuv-key-on *b* 3 #x1000)
  (check "attack shift 12: the counter takes two samples a step of 7"
         (loop for k below 4 do (spuv-envelope *b* 3 #x3000 #x0000) collect (aref (spuv-env *b*) 3)) '(0 7 7 14))
  ;; counter 4000h, then a step of 7, then 4000h again; keyed off there, a release at shift 12 counts from 0 again
  (spuv-key-on *b* 3 #x1000)
  (dotimes (k 3) (spuv-envelope *b* 3 #x3000 #x000C))
  (spuv-key-off *b* 3)
  (spuv-envelope *b* 3 #x3000 #x000C)
  (check "key off starts the rate counter over: no step at the first release sample" (state 3) '(4 7))
  ;; sustain, linear decrease at its fastest, - 4000h, from 100h: held at 0, still in sustain
  (spuv-key-on *b* 3 #x1000)
  (setf (aref (spuv-phase *b*) 3) 3 (aref (spuv-env *b*) 3) #x100)
  (spuv-envelope *b* 3 #x0000 #x4000)
  (check "a decreasing envelope stops at 0" (state 3) '(3 0))
  ;; ---- the noise generator
  (spuv-reset *b*)
  ;; the timer 0 - 4 < 0: level 1 -> 1 * 2 + parity (bits 15, 12, 11, 10 of 1, inverted: 1) = 3
  (spuv-noise-step *b* 0 4)
  (check "the noise generator's first step from 1: 3" (spuv-noise *b*) 3)
  (spuv-noise-step *b* 0 4)
  (check "its timer was loaded with 20000h: no step the next sample" (spuv-noise *b*) 3)
  ;; ---- a volume register
  ;; fixed: 15 bits signed, times 2
  (check "a volume register: fixed 3FFFh and 4000h; a sweep taken at its end, up and down"
         (list (spu-volume-level #x3FFF) (spu-volume-level #x4000) (spu-volume-level #x8000) (spu-volume-level #xA000))
         '(#x7FFE #x-8000 #x7FFF 0))
  ;; ---- the reset
  (spuv-key-on *b* 5 #x1000)
  (setf (spuv-endx *b*) 7)
  (spuv-reset *b*)
  (check "the reset: every voice off, ENDX 0, the noise generator at 1" (list (state 5) (spuv-endx *b*) (spuv-noise *b*)) '((0 0) 0 1))
  nil)

(spu-main)
