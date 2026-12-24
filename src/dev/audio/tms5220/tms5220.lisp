;;;; tms5220.lisp - Texas Instruments TMS5220 LPC-10 speech synthesizer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared speech chip used in TI-99/4A Speech Synthesizer, Apple II Echo II,
;;;; Acorn BBC Micro speech upgrade, and classic Atari/Williams/Bally arcade boards.
;;;;
;;;; Features:
;;;;   - 16-byte host-fed FIFO with TS (bit 7), BL (bit 6, <=8 B), BE (bit 5, 0 B) status flags
;;;;   - Commands: TMS5220-COMMAND, below
;;;;   - LSB-first LPC-10 bit-stream decoder (energy, repeat, pitch, K1..K10, STOP=15)
;;;;   - 10-stage fixed-point Q9 LPC lattice filter (voiced chirp + 13-bit LFSR unvoiced) at 8 kHz

(in-package :dev.audio.tms5220)

(defconstant +tms5220-ts+ #x80)
(defconstant +tms5220-bl+ #x40)
(defconstant +tms5220-be+ #x20)

(declaim (type (simple-array u8 (16)) *tms5220-fifo*)
         (type (simple-array u16 (16)) *tms5220-energy-tab*)
         (type (simple-array u16 (64)) *tms5220-pitch-tab*)
         (type (simple-array s16 (32)) *tms5220-k1-tab* *tms5220-k2-tab*)
         (type (simple-array s16 (16)) *tms5220-k3-tab* *tms5220-k4-tab*
               *tms5220-k5-tab* *tms5220-k6-tab* *tms5220-k7-tab*)
         (type (simple-array s16 (8)) *tms5220-k8-tab* *tms5220-k9-tab* *tms5220-k10-tab*)
         (type (simple-array s16 (41)) *tms5220-chirp*)
         (type (simple-array s32 (10)) *tms5220-k* *tms5220-x*)
         (type u8 *tms5220-fifo-head* *tms5220-fifo-tail* *tms5220-fifo-count*
               *tms5220-bit-pos* *tms5220-speak-ext* *tms5220-talking* *tms5220-irq*
               *tms5220-frame-pos*)
         (type u16 *tms5220-energy* *tms5220-pitch* *tms5220-pitch-cnt* *tms5220-lfsr*)
         (type s32 *tms5220-out*)
         (type u64 *tms5220-writes*))

;; TMS5220 4-bit energy table (index 0 = silence, index 15 = STOP frame)
(defparameter *tms5220-energy-tab*
  (make-array 16 :element-type 'u16
              :initial-contents '(0 2 3 4 6 8 11 16 23 32 45 64 90 128 180 0)))

;; TMS5220 6-bit pitch period table (index 0 = unvoiced white noise)
(defparameter *tms5220-pitch-tab*
  (make-array 64 :element-type 'u16
              :initial-contents
              '(  0  15  16  17  18  19  20  21  22  23  24  25  26  27  28  29
                 30  31  32  33  35  36  37  38  40  41  42  44  45  47  48  50
                 52  53  55  57  59  61  63  65  68  70  73  75  78  81  84  87
                 90  93  97 100 104 108 112 116 121 126 131 136 142 148 155 162)))

;; TMS5220 Q9 reflection coefficient tables (K1..K10, scaled to -512..+511)
(defparameter *tms5220-k1-tab*
  (make-array 32 :element-type 's16
              :initial-contents
              '(-501 -498 -497 -495 -493 -491 -488 -482 -478 -474 -469 -464 -459 -452 -445 -437
                -412 -380 -339 -288 -227 -158  -81   -1   80  157  226  287  337  379  411  436)))

(defparameter *tms5220-k2-tab*
  (make-array 32 :element-type 's16
              :initial-contents
              '(-328 -303 -274 -244 -211 -175 -138  -99  -59  -18   24   64  105  143  180  215
                 248  278  306  331  354  374  392  408  422  435  445  455  463  470  476  506)))

(defparameter *tms5220-k3-tab*
  (make-array 16 :element-type 's16
              :initial-contents
              '(-441 -387 -333 -279 -225 -171 -117  -63   -9   45   98  152  206  260  314  368)))

(defparameter *tms5220-k4-tab*
  (make-array 16 :element-type 's16
              :initial-contents
              '(-328 -273 -217 -161 -106  -50    5   61  116  172  228  283  339  394  450  492)))

(defparameter *tms5220-k5-tab*
  (make-array 16 :element-type 's16
              :initial-contents
              '(-328 -282 -235 -189 -142  -96  -50   -3   43   90  136  182  229  275  322  368)))

(defparameter *tms5220-k6-tab*
  (make-array 16 :element-type 's16
              :initial-contents
              '(-256 -212 -168 -123  -79  -35   10   54   98  143  187  232  276  320  365  409)))

(defparameter *tms5220-k7-tab*
  (make-array 16 :element-type 's16
              :initial-contents
              '(-308 -260 -212 -165 -117  -70  -22   25   73  120  168  215  263  310  358  405)))

(defparameter *tms5220-k8-tab*
  (make-array 8 :element-type 's16
              :initial-contents '(-256 -161  -66   29  124  219  314  409)))

(defparameter *tms5220-k9-tab*
  (make-array 8 :element-type 's16
              :initial-contents '(-256 -176  -96  -15   65  145  225  306)))

(defparameter *tms5220-k10-tab*
  (make-array 8 :element-type 's16
              :initial-contents '(-205 -132  -59   14   87  160  234  307)))

;; TMS5220 voiced chirp excitation waveform (41 samples, signed 8-bit)
(defparameter *tms5220-chirp*
  (make-array 41 :element-type 's16
              :initial-contents
              '(   0   42  -42   64  -64   84  -84  104 -104  120 -120  127 -127  116 -116   96
                 -96   72  -72   48  -48   28  -28   14  -14    6   -6    2   -2    0    0    0
                   0    0    0    0    0    0    0    0    0)))

(defparameter *tms5220-fifo* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *tms5220-k* (make-array 10 :element-type 's32 :initial-element 0))
(defparameter *tms5220-x* (make-array 10 :element-type 's32 :initial-element 0))

(defparameter *tms5220-fifo-head* 0)
(defparameter *tms5220-fifo-tail* 0)
(defparameter *tms5220-fifo-count* 0)
(defparameter *tms5220-bit-pos* 0)
(defparameter *tms5220-speak-ext* 0)
(defparameter *tms5220-talking* 0)
(defparameter *tms5220-irq* 0)
(defparameter *tms5220-frame-pos* 0)
(defparameter *tms5220-energy* 0)
(defparameter *tms5220-pitch* 0)
(defparameter *tms5220-pitch-cnt* 0)
(defparameter *tms5220-lfsr* #x1FFF)
(defparameter *tms5220-out* 0)
(defparameter *tms5220-writes* 0)

(defun tms5220-clear-fifo ()
  (dotimes (i 16) (setf (aref *tms5220-fifo* i) 0))
  (setq *tms5220-fifo-head* 0 *tms5220-fifo-tail* 0
        *tms5220-fifo-count* 0 *tms5220-bit-pos* 0)
  nil)

(defun tms5220-clear-filter ()
  (dotimes (i 10)
    (setf (aref *tms5220-k* i) 0
          (aref *tms5220-x* i) 0))
  (setq *tms5220-energy* 0 *tms5220-pitch* 0 *tms5220-pitch-cnt* 0
        *tms5220-frame-pos* 0 *tms5220-out* 0)
  nil)

(defun tms5220-reset ()
  "hard reset TMS5220 FIFO, command state, and 10-stage lattice filter"
  (tms5220-clear-fifo)
  (tms5220-clear-filter)
  (setq *tms5220-speak-ext* 0 *tms5220-talking* 0 *tms5220-irq* 0
        *tms5220-lfsr* #x1FFF *tms5220-writes* 0)
  nil)

(defun tms5220-fifo-bits-avail ()
  (if (= *tms5220-fifo-count* 0)
      0
      (- (ash *tms5220-fifo-count* 3) *tms5220-bit-pos*)))

(defun tms5220-read-bits (nbits)
  "extract NBITS (1..8) LSB-first from the 16-byte FIFO; returns -1 on underflow"
  (declare (type u32 nbits))
  (if (< (tms5220-fifo-bits-avail) nbits)
      -1
      (let ((val 0))
        (declare (type s32 val))
        (dotimes (i nbits)
          (let* ((b (aref *tms5220-fifo* *tms5220-fifo-head*))
                 (bit (logand (ash b (- (the s32 *tms5220-bit-pos*))) 1)))
            (declare (type u8 b) (type u32 bit))
            (when (/= bit 0)
              (setq val (logior val (ash 1 i))))
            (setq *tms5220-bit-pos* (+ *tms5220-bit-pos* 1))
            (when (>= *tms5220-bit-pos* 8)
              (setq *tms5220-bit-pos* 0
                    *tms5220-fifo-head* (logand (+ *tms5220-fifo-head* 1) 15)
                    *tms5220-fifo-count* (- *tms5220-fifo-count* 1)))))
        val)))

(defcommands tms5220-command :width 8
  ;; the speech ROM's commands (read a byte, read and branch, load its address, speak): there is no ROM here
  :unknown (nil)
  :doc "a byte written while no external speech runs")
(definsn tms5220-command tms5220-nop "- 000 ----" nil)
(definsn tms5220-command tms5220-speak-external "- 110 ----"
  (:doc "the bytes written from now on are speech; the empty FIFO asks for them")
  (tms5220-clear-fifo)
  (tms5220-clear-filter)
  (setq *tms5220-speak-ext* 1
        *tms5220-talking* 1
        *tms5220-irq* 1))
(definsn tms5220-command tms5220-stop "- 111 ----" (:doc "RESET")
  (tms5220-clear-fifo)
  (tms5220-clear-filter)
  (setq *tms5220-speak-ext* 0
        *tms5220-talking* 0
        *tms5220-irq* 0))
(define-commands tms5220-command :run tms5220-run-command)

(defun tms5220-write (val)
  "host write to TMS5220: FIFO data byte during SPEAK EXTERNAL, else command byte"
  (declare (type u8 val))
  (setq *tms5220-writes* (+ *tms5220-writes* 1))
  (if (/= *tms5220-speak-ext* 0)
      (when (< *tms5220-fifo-count* 16)
        (setf (aref *tms5220-fifo* *tms5220-fifo-tail*) val)
        (setq *tms5220-fifo-tail* (logand (+ *tms5220-fifo-tail* 1) 15)
              *tms5220-fifo-count* (+ *tms5220-fifo-count* 1)))
      (tms5220-run-command val))
  nil)

(defun tms5220-read-status ()
  "read status byte: TS(7) | BL(6, count<=8) | BE(5, count==0); clears IRQ latch"
  (setq *tms5220-irq* 0)
  (logior (if (/= *tms5220-talking* 0) +tms5220-ts+ 0)
          (if (<= *tms5220-fifo-count* 8) +tms5220-bl+ 0)
          (if (= *tms5220-fifo-count* 0) +tms5220-be+ 0)))

(defun tms5220-irq-p ()
  (if (or (/= *tms5220-irq* 0)
          (and (/= *tms5220-speak-ext* 0) (<= *tms5220-fifo-count* 8)))
      1 0))

(defun tms5220-ready-p ()
  (if (< *tms5220-fifo-count* 16) 1 0))

;;; BY HAND (#4605): a frame's fields out of the bit stream, and the lattice filter of ten stages. Wanted: a form for a
;;; packed stream's fields, and one for a chain of equal filter stages.
(defun tms5220-decode-frame ()
  "decode one LPC-10 frame from FIFO into energy, pitch, and K1..K10"
  (let ((eidx (tms5220-read-bits 4)))
    (declare (type s32 eidx))
    (when (< eidx 0)
      ;; FIFO underflow ends SPEAK EXTERNAL cleanly
      (setq *tms5220-talking* 0 *tms5220-speak-ext* 0 *tms5220-energy* 0 *tms5220-irq* 1)
      (return-from tms5220-decode-frame nil))
    (when (= eidx 15)
      ;; STOP frame
      (setq *tms5220-talking* 0 *tms5220-speak-ext* 0 *tms5220-energy* 0 *tms5220-irq* 1)
      (return-from tms5220-decode-frame nil))
    (setq *tms5220-energy* (aref *tms5220-energy-tab* eidx))
    (when (= eidx 0)
      ;; Silence frame (no repeat/pitch/K bits follow)
      (setq *tms5220-pitch* 0)
      (return-from tms5220-decode-frame nil))
    (let ((rep (tms5220-read-bits 1))
          (pidx (tms5220-read-bits 6)))
      (declare (type s32 rep pidx))
      (when (or (< rep 0) (< pidx 0))
        (setq *tms5220-talking* 0 *tms5220-speak-ext* 0 *tms5220-energy* 0 *tms5220-irq* 1)
        (return-from tms5220-decode-frame nil))
      (setq *tms5220-pitch* (aref *tms5220-pitch-tab* pidx))
      (when (= rep 0)
        (let ((i1 (tms5220-read-bits 5))
              (i2 (tms5220-read-bits 5))
              (i3 (tms5220-read-bits 4))
              (i4 (tms5220-read-bits 4)))
          (declare (type s32 i1 i2 i3 i4))
          (when (or (< i1 0) (< i2 0) (< i3 0) (< i4 0))
            (setq *tms5220-talking* 0 *tms5220-speak-ext* 0 *tms5220-energy* 0 *tms5220-irq* 1)
            (return-from tms5220-decode-frame nil))
          (setf (aref *tms5220-k* 0) (aref *tms5220-k1-tab* i1)
                (aref *tms5220-k* 1) (aref *tms5220-k2-tab* i2)
                (aref *tms5220-k* 2) (aref *tms5220-k3-tab* i3)
                (aref *tms5220-k* 3) (aref *tms5220-k4-tab* i4))
          (if (= pidx 0)
              (progn
                (setf (aref *tms5220-k* 4) 0 (aref *tms5220-k* 5) 0
                      (aref *tms5220-k* 6) 0 (aref *tms5220-k* 7) 0
                      (aref *tms5220-k* 8) 0 (aref *tms5220-k* 9) 0))
              (let ((i5 (tms5220-read-bits 4))
                    (i6 (tms5220-read-bits 4))
                    (i7 (tms5220-read-bits 4))
                    (i8 (tms5220-read-bits 3))
                    (i9 (tms5220-read-bits 3))
                    (i10 (tms5220-read-bits 3)))
                (declare (type s32 i5 i6 i7 i8 i9 i10))
                (when (or (< i5 0) (< i6 0) (< i7 0) (< i8 0) (< i9 0) (< i10 0))
                  (setq *tms5220-talking* 0 *tms5220-speak-ext* 0 *tms5220-energy* 0 *tms5220-irq* 1)
                  (return-from tms5220-decode-frame nil))
                (setf (aref *tms5220-k* 4) (aref *tms5220-k5-tab* i5)
                      (aref *tms5220-k* 5) (aref *tms5220-k6-tab* i6)
                      (aref *tms5220-k* 6) (aref *tms5220-k7-tab* i7)
                      (aref *tms5220-k* 7) (aref *tms5220-k8-tab* i8)
                      (aref *tms5220-k* 8) (aref *tms5220-k9-tab* i9)
                      (aref *tms5220-k* 9) (aref *tms5220-k10-tab* i10))))))))
  nil)

(defun tms5220-lattice (u)
  "the excitation U through the ten stages of the reflection coefficients -> the speech sample"
  (declare (type s32 u))
  (let ((i 9))
    (declare (type s32 i))
    (loop while (>= i 0) do
      (let* ((ki (aref *tms5220-k* i))
             (xi (aref *tms5220-x* i))
             (nu (max -32768 (min 32767 (- u (ash (* ki xi) -9))))))
        (declare (type s32 ki xi nu))
        (setq u nu)
        (when (< i 9)
          (setf (aref *tms5220-x* (+ i 1))
                (max -32768 (min 32767 (+ xi (ash (* ki u) -9)))))))
      (setq i (- i 1))))
  (setf (aref *tms5220-x* 0) u)
  u)

;; one sample of 8 kHz; it waits for a byte before the first frame
(defvoice tms5220-lpc ()
  (:while (and (/= *tms5220-talking* 0) (or (/= *tms5220-frame-pos* 0) (> *tms5220-fifo-count* 0))) :silent)
  (:branch (:while (= *tms5220-frame-pos* 0)) (:do (tms5220-decode-frame)))
  (:while (/= *tms5220-talking* 0))                                     ; a stop frame, or the FIFO ran dry
  (:branch (:every 200 :up *tms5220-frame-pos*))                        ; a frame is 25 ms
  (:let (u s32 0))                                                      ; the excitation
  (:branch (:while (> *tms5220-energy* 0))
           (:branch (:while (= *tms5220-pitch* 0))                      ; unvoiced: noise of 13 bits
                    (:let (bit u32 (logand *tms5220-lfsr* 1)))
                    (:shift *tms5220-lfsr* :right 13
                            (logand (logxor *tms5220-lfsr* (ash *tms5220-lfsr* -1) (ash *tms5220-lfsr* -2)
                                            (ash *tms5220-lfsr* -12))
                                    1))
                    (:set u (if (/= bit 0)
                                (ash (the s32 *tms5220-energy*) 5)
                                (- (ash (the s32 *tms5220-energy*) 5)))))
           (:branch (:while (/= *tms5220-pitch* 0))                     ; voiced: the chirp, once a pitch period
                    (:set u (ash (* (if (< *tms5220-pitch-cnt* 41)
                                        (the s32 (aref *tms5220-chirp* *tms5220-pitch-cnt*))
                                        0)
                                    (the s32 *tms5220-energy*))
                                 -1))
                    (:every *tms5220-pitch* :up *tms5220-pitch-cnt*)))
  (:call y (tms5220-lattice u))
  (:level y))

(defsoundchip tms5220 :divider 80 :reset (tms5220-reset) :step (tms5220-step) :out ((tms5220-sample))
  :voices (tms5220-lpc) :latch *tms5220-out*)
