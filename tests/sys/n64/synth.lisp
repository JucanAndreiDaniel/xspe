;;;; synth.lisp - the N64's audio on a synth host (an OPL2): the AI's PCM through the analysis to the chip's writes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The N64 has no notes to give: its music is PCM the RSP mixes from the game's sequence player (libultra's,
;;;; on the CPU), so its path to a chip is the analysis (src/lib/synth.lisp). No CPU runs: the case queues AI
;;;; buffers as a game does (a 440 Hz sine, then a 440 + 659.26 Hz chord, then silence, at 32 kHz) and runs the
;;;; machine's events; the reference host has an OPL2 and a ring at 44100 Hz. It prints the chip's writes: the
;;;; sine's voice (A4: F-number 244h, block 4), the chord's second (E5), the key-offs.

(in-package :sys.n64)

(setq *ref-aout-keep* nil *ref-aout-interp* 255 *ref-aout-rate* 44100 lib:*ref-synth-chip* 2)
(setq *rdram-size* #x800000)
(n64-power-on)
(n64-reset)
(setq *audio-on* 1)

(defun wr32 (p v) (mips-bus-write32 p v))
(defun advance (cycles) (setq *now* (+ *now* cycles)) (run-events))

;; 12 buffers of 1024 frames: 4 of the sine, 4 of the chord, 4 of silence (a buffer 32 ms)
(dotimes (i (* 12 1024))
  (let* ((part (floor i 4096)) (tt (/ i 32000d0))
         (x (case part
              (0 (* 8192d0 (sin (* 2d0 3.141592653589793d0 440d0 tt))))
              (1 (+ (* 8192d0 (sin (* 2d0 3.141592653589793d0 440d0 tt)))
                    (* 8192d0 (sin (* 2d0 3.141592653589793d0 659.2551d0 tt)))))
              (t 0d0)))
         (s (logand (round x) #xFFFF)))
    (mem-write 32 (+ #x10000 (* 4 i)) (logior (ash s 16) s))))

(wr32 #x04500010 (- (floor 48681812 32000) 1))
(wr32 #x04500008 1)
(dotimes (b 12)
  (wr32 #x04500000 (+ #x10000 (* b 4096))) (wr32 #x04500004 4096)
  (advance (+ *ai-duration* 1)))

(let ((l (reverse lib:*ref-synth-log*)) (keys nil))
  (dolist (w l)
    (when (or (and (>= (first w) #xA0) (<= (first w) #xA8)) (and (>= (first w) #xB0) (<= (first w) #xB8)))
      (push (format nil "~3,'0x=~2,'0x" (first w) (second w)) keys)))
  (format t "synth chip ~d: ~d writes~%" (lib:aout-synth-chip) (length l))
  (format t "pitch and key writes, in order: ~{~a~^ ~}~%" (reverse keys)))
