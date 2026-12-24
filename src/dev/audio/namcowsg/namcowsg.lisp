;;;; namcowsg.lisp - Namco 3-voice 4-bit wavetable sound generator (WSG).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared 3-voice wavetable PSG used across classic Namco Z80 arcade boards.
;;;; Register map (32 bytes, 00h..1Fh, low nibble significant):
;;;;   00h..04h  Voice 0 20-bit phase accumulator (nibbles 0..4, LSB first)
;;;;   05h       Voice 0 waveform select (bits 2..0 -> 1 of 8 x 32-sample waves)
;;;;   06h..09h  Voice 1 16-bit phase accumulator (bits 19..4)
;;;;   0Ah       Voice 1 waveform select (bits 2..0)
;;;;   0Bh..0Eh  Voice 2 16-bit phase accumulator (bits 19..4)
;;;;   0Fh       Voice 2 waveform select (bits 2..0)
;;;;   10h..14h  Voice 0 20-bit frequency increment (nibbles 0..4, LSB first)
;;;;   15h       Voice 0 volume (bits 3..0, 0..15)
;;;;   16h..19h  Voice 1 16-bit frequency increment (bits 19..4)
;;;;   1Ah       Voice 1 volume (bits 3..0, 0..15)
;;;;   1Bh..1Eh  Voice 2 16-bit frequency increment (bits 19..4)
;;;;   1Fh       Voice 2 volume (bits 3..0, 0..15)

(in-package :dev.audio.namcowsg)

(declaim (type (simple-array u8 (32)) *wsg-regs*)
         (type (simple-array u8 (256)) *wsg-prom*)
         (type (simple-array u32 (3)) *wsg-phase* *wsg-freq*)
         (type (simple-array u8 (3)) *wsg-wave* *wsg-vol*)
         (type u8 *wsg-enable*)
         (type s32 *wsg-out*)
         (type u64 *wsg-writes*))

(defparameter *wsg-regs* (make-array 32 :element-type 'u8 :initial-element 0))
;; 256-byte wave PROM (8 waveforms x 32 4-bit samples, 0..15 centered at 8)
(defparameter *wsg-prom* (make-array 256 :element-type 'u8 :initial-element 8))
(defparameter *wsg-phase* (make-array 3 :element-type 'u32 :initial-element 0))
(defparameter *wsg-freq* (make-array 3 :element-type 'u32 :initial-element 0))
(defparameter *wsg-wave* (make-array 3 :element-type 'u8 :initial-element 0))
(defparameter *wsg-vol* (make-array 3 :element-type 'u8 :initial-element 0))
(defparameter *wsg-enable* 1)
(defparameter *wsg-out* 0)
(defparameter *wsg-writes* 0)

;; Built-in default 32-sample sine waveform (4-bit 0..15) for PROM wave 0
(declaim (type (simple-array u8 (32)) *wsg-sine32*))
(defparameter *wsg-sine32*
  (make-array 32 :element-type 'u8
              :initial-contents '(8 9 11 12 13 14 15 15 15 15 14 13 12 11 9 8
                                  7 5  4  3  2  1  0  0  0  0  1  2  3  4 5 7)))

(defun wsg-init-default-prom ()
  "populate 8 default 32-sample 4-bit waveforms in the 256-byte wave PROM"
  (dotimes (i 32)
    ;; Wave 0: sine
    (setf (aref *wsg-prom* i) (aref *wsg-sine32* i))
    ;; Wave 1: triangle
    (let ((tri (if (< i 16) i (- 31 i))))
      (declare (type u8 tri))
      (setf (aref *wsg-prom* (+ 32 i)) tri))
    ;; Wave 2: sawtooth
    (setf (aref *wsg-prom* (+ 64 i)) (ash i -1))
    ;; Wave 3: 50% square
    (setf (aref *wsg-prom* (+ 96 i)) (if (< i 16) 15 0))
    ;; Wave 4: 25% pulse
    (setf (aref *wsg-prom* (+ 128 i)) (if (< i 8) 15 0))
    ;; Wave 5: octave-doubled sine
    (setf (aref *wsg-prom* (+ 160 i)) (aref *wsg-sine32* (logand (* i 2) 31)))
    ;; Wave 6: stepped harmonic
    (let ((h (logand (+ (aref *wsg-sine32* i) (ash (aref *wsg-sine32* (logand (* i 3) 31)) -1)) #x0F)))
      (declare (type u8 h))
      (setf (aref *wsg-prom* (+ 192 i)) h))
    ;; Wave 7: rectified half-sine
    (setf (aref *wsg-prom* (+ 224 i)) (if (< i 16) (aref *wsg-sine32* i) 8)))
  nil)

(defun wsg-reset ()
  "reset Namco WSG registers, phase accumulators and default wave PROM"
  (dotimes (i 32) (setf (aref *wsg-regs* i) 0))
  (dotimes (v 3)
    (setf (aref *wsg-phase* v) 0
          (aref *wsg-freq* v) 0
          (aref *wsg-wave* v) 0
          (aref *wsg-vol* v) 0))
  (wsg-init-default-prom)
  (setq *wsg-enable* 1 *wsg-out* 0 *wsg-writes* 0)
  nil)

(defun wsg-set-prom-byte (idx v)
  "program byte IDX (0..255) of the 8x32 4-bit waveform PROM"
  (declare (type u8 idx v))
  (setf (aref *wsg-prom* idx) (logand v #x0F))
  nil)

(defun wsg-set-enable (en)
  "enable (1) or mute (0) Namco WSG audio output"
  (declare (type u8 en))
  (setq *wsg-enable* (if (/= en 0) 1 0))
  nil)

;; the registers hold a nibble each. A voice's phase and frequency are 20 bits, the lowest nibble first; the voices 1 and 2
;; have no register for bits 3..0
(defdevice wsg-reg :size #x20 :width 8)

(defmacro wsg-word (register count low)
  "COUNT registers of REGISTER as one number, the first at bit LOW"
  `(logior ,@(loop for i below count collect `(ash (devreg wsg-reg ,register ,i) ,(+ low (* 4 i))))))

(defmacro defwsgreg (name offset count &rest write)
  `(defdevreg wsg-reg ,name (,offset :count ,count) :place (aref *wsg-regs* (+ ,offset i)) :keep #x0F :write ,write))

(defwsgreg phase-0     #x00 5 (setf (aref *wsg-phase* 0) (wsg-word phase-0 5 0)))
(defwsgreg wave-0      #x05 1 (wsg-rebuild-voice-0))
(defwsgreg phase-1     #x06 4 (setf (aref *wsg-phase* 1) (wsg-word phase-1 4 4)))
(defwsgreg wave-1      #x0A 1 (wsg-rebuild-voice-1))
(defwsgreg phase-2     #x0B 4 (setf (aref *wsg-phase* 2) (wsg-word phase-2 4 4)))
(defwsgreg wave-2      #x0F 1 (wsg-rebuild-voice-2))
(defwsgreg frequency-0 #x10 5 (wsg-rebuild-voice-0))
(defwsgreg volume-0    #x15 1 (wsg-rebuild-voice-0))
(defwsgreg frequency-1 #x16 4 (wsg-rebuild-voice-1))
(defwsgreg volume-1    #x1A 1 (wsg-rebuild-voice-1))
(defwsgreg frequency-2 #x1B 4 (wsg-rebuild-voice-2))
(defwsgreg volume-2    #x1F 1 (wsg-rebuild-voice-2))

(defmacro define-wsg-rebuild (name voice count low)
  `(defun ,name ()
     "reconstruct the frequency, waveform and volume of a voice from its registers"
     (setf (aref *wsg-freq* ,voice) (wsg-word ,(intern (format nil "FREQUENCY-~D" voice)) ,count ,low)
           (aref *wsg-wave* ,voice) (logand (devreg wsg-reg ,(intern (format nil "WAVE-~D" voice)) 0) 7)
           (aref *wsg-vol*  ,voice) (devreg wsg-reg ,(intern (format nil "VOLUME-~D" voice)) 0))
     nil))
(define-wsg-rebuild wsg-rebuild-voice-0 0 5 0)
(define-wsg-rebuild wsg-rebuild-voice-1 1 4 4)
(define-wsg-rebuild wsg-rebuild-voice-2 2 4 4)
(define-device-access wsg-reg)

(defun wsg-write (reg v)
  "write low nibble of V to WSG register REG (00h..1Fh)"
  (declare (type u8 reg v))
  (setq *wsg-writes* (+ *wsg-writes* 1))
  (wsg-reg-write reg v)
  nil)

(defun wsg-read (reg)
  "read WSG register REG (00h..1Fh)"
  (declare (type u8 reg))
  (wsg-reg-read reg))

(defvoice wsg-voice (v 3)               ; a phase of 20 bits, its top five the place in the wave
  (:add (aref *wsg-phase* v) (aref *wsg-freq* v) 20)
  (:wave (- (the s32 (aref *wsg-prom* (logior (ash (aref *wsg-wave* v) 5) (ash (aref *wsg-phase* v) -15)))) 8)
         (* 24 (aref *wsg-vol* v))))

(defsoundchip namcowsg :divider 32 :reset (wsg-reset) :step (wsg-step) :out ((wsg-sample))
  :voices (wsg-voice) :gate (= *wsg-enable* 1) :latch *wsg-out*)
