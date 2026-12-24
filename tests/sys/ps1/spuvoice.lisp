;;;; spuvoice.lisp - the SPU's voices pinned through its ports: every sample of two voices, the envelopes, the flags.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Five voices play ADPCM streams of the test's own (every filter, shifts
;;;; 0 to 13, loop start, loop end with and without repeat) for eight
;;;; phases of 512 samples, each phase with other settings: the ADSR's
;;;; linear and exponential modes in both directions and their shift
;;;; ranges, key off, pitch modulation, pitches up to the 4000h limit,
;;;; noise, ENVX and the repeat address written while a voice plays, the
;;;; IRQ address in a stream. Voices 1 and 3 are the ones the SPU writes to
;;;; its capture buffers ([PSXSPX] "Capture Interrupt"), a sample each
;;;; sample: after each phase the test prints a hash of both buffers, which
;;;; is a hash of every sample the two voices gave, with what the ports
;;;; show (ENVX, ENDX, the repeat addresses, the current volumes, STATX).
;;;; tests/golden/ps1_spuvoice.out holds the output; it was made before the
;;;; voices moved to src/dev/audio/spu and did not change with the move.

(in-package :sys.ps1)

(defun advance (cycles)
  "the machine's clock CYCLES on, its events run"
  (setq *now* (+ *now* cycles))
  (run-events))

(defvar *lcg* 12345)
(defun lcg-byte ()
  (setq *lcg* (logand (+ (* *lcg* 1103515245) 12345) #x7FFFFFFF))
  (logand (ash *lcg* -16) #xFF))

(defun sw (off v) "a halfword to the SPU register at 1F801C00h + OFF" (bus-write16 (+ #x1F801C00 off) v))
(defun sr (off) (mips-bus-read16 (+ #x1F801C00 off)))

(defun stream (addr blocks)
  "ADPCM blocks at SPU RAM byte ADDR through the FIFO: each (shift filter flags), its 14 data bytes from the generator"
  (sw #x1A6 (ash addr -3))
  (dolist (b blocks)
    (sw #x1A8 (logior (first b) (ash (second b) 4) (ash (third b) 8)))
    (dotimes (k 7) (sw #x1A8 (logior (lcg-byte) (ash (lcg-byte) 8))))))

(defun voice (v start pitch adsr1 adsr2 voll volr)
  (let ((o (* 16 v)))
    (sw (+ o 6) (ash start -3)) (sw (+ o 4) pitch) (sw (+ o 8) adsr1) (sw (+ o 10) adsr2) (sw o voll) (sw (+ o 2) volr)))

(defun ram-hash (a n)
  (let ((h #x811C9DC5))
    (dotimes (i n) (setq h (logand (* (logxor h (aref *spu-ram* (+ a i))) #x01000193) #xFFFFFFFF)))
    h))

(defun phase (what)
  "512 samples, then what the ports and the capture buffers show"
  (dotimes (k 16) (advance (* 768 32)))
  (format t "~A~%  capture of voice 1 ~8,'0X, of voice 3 ~8,'0X~%" what (ram-hash #x800 #x400) (ram-hash #xC00 #x400))
  (format t "  ENVX~{ ~4,'0X~}; ENDX ~4,'0X ~4,'0X; repeat~{ ~4,'0X~}; volumes~{ ~4,'0X~}; STATX ~4,'0X~%"
          (loop for v below 5 collect (sr (+ (* 16 v) 12)))
          (sr #x19C) (sr #x19E)
          (loop for v below 5 collect (sr (+ (* 16 v) 14)))
          (loop for v below 5 append (list (sr (+ #x200 (* 4 v))) (sr (+ #x202 (* 4 v)))))
          (sr #x1AE)))

(defun spuvoice-main ()
  (ps1-reset)
  (sw #x1AC 4)
  (sw #x1AA #xC000)
  (sw #x180 #x3FFF) (sw #x182 #x3FFF)
  ;; A: every filter, shifts 0 to 13, a loop over all of it; B: ends without repeat; C: loops on its second block
  (stream #x1000 '((0 0 4) (3 1 0) (7 2 0) (12 3 0) (13 4 0) (5 2 3)))
  (stream #x2000 '((4 2 0) (9 1 0) (2 3 1)))
  (stream #x3000 '((6 4 0) (1 1 4) (8 3 3)))
  ;; ---- 1: five voices keyed on
  (voice 0 #x1000 #x1000 #x0000 #x0000 #x3FFF #x3FFF)
  (voice 1 #x1000 #x0800 #x0A3C #x4D48 #x2000 #x1000)
  (voice 2 #x1000 #x1000 #x0000 #x0000 #x1000 #x1000)
  (voice 3 #x3000 #x2000 #x9318 #xC724 #x3FFF #x0800)
  (voice 4 #x2000 #x1000 #x0000 #x0000 #x3FFF #x3FFF)
  (sw #x194 4)                             ; voice 2 is noise
  (sw #x1AA #xCE00)                        ; the noise clock: shift 3, step 2
  (sw #x188 #x1F)
  (phase "1 keyed on: linear and exponential attacks, decays, a stream that ends without repeat (voice 4)")
  ;; ---- 2: pitch modulation, voice 1 by voice 0 and voice 3 by the noise voice
  (sw #x190 #xA)
  (sw #x14 #x1800) (sw #x34 #x0C00)
  (phase "2 pitch modulation of voices 1 and 3, sustain running")
  ;; ---- 3: key off
  (sw #x18C #xA)
  (phase "3 voices 1 and 3 keyed off: linear and exponential release")
  ;; ---- 4: a voice on the stream with no repeat at nearly the top pitch; a noise voice; sweep volumes
  (sw #x190 0)
  (voice 1 #x2000 #x3FFF #x0000 #x0000 #x3FFF #x3FFF)
  (voice 3 #x1000 #x1000 #x0000 #x001F #xA000 #x8000)
  (sw #x194 #xC)
  (sw #x188 #xA)
  (phase "4 voice 1 at pitch 3FFFh to its end; voice 3 noise; volume sweeps")
  ;; ---- 5: pitches above 4000h, modulation again, an exponential attack at shift 10
  (sw #x194 4)
  (sw #x190 #xA)
  (voice 1 #x1000 #x7FFF #x0000 #x0000 #x3FFF #x3FFF)
  (voice 3 #x1000 #xFFFF #xA81F #x0000 #x3FFF #x3FFF)
  (sw #x188 #xA)
  (phase "5 pitches 7FFFh and FFFFh with modulation; exponential attack, shift 10")
  ;; ---- 6: exponential attacks at shifts 11 and 12, exponential sustain upwards
  (sw #x190 0)
  (voice 1 #x3000 #x1000 #xAC0F #x8200 #x3FFF #x3FFF)
  (voice 3 #x1000 #x0400 #xB00F #x8300 #x3FFF #x3FFF)
  (sw #x188 #xA)
  (phase "6 exponential attacks at shifts 11 and 12, exponential sustain upwards")
  ;; ---- 7: ENVX and the repeat address written while the voices play
  (sw #x1C #x2345) (sw #x3C #x7FFF)
  (sw #x1E (ash #x3010 -3)) (sw #x3E (ash #x2000 -3))
  (phase "7 ENVX and the repeat address written")
  ;; ---- 8: the IRQ address in stream A, the interrupt enabled
  (sw #x1A4 (ash #x1020 -3))
  (sw #x1AA #xCE40)
  (voice 1 #x1000 #x1000 #x0000 #x0000 #x3FFF #x3FFF)
  (sw #x188 2)
  (phase "8 the IRQ address in a stream: STATX bit 6")
  (format t "IRQ9 in I_STAT: ~D~%" (bit-at *i-stat* 9))
  nil)

(spuvoice-main)
