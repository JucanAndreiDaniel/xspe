;;;; mixer.lisp - the Sound Blaster's mixers: the Pro's CT1345 and the SB16's CT1745, their volumes on the output.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 2x4h selects a register, 2x5h reads and writes it ([SB16HW]). Register
;;;; 00h resets the mixer to its defaults.
;;;;
;;;; The CT1345 (the Pro): 04h voice, 22h master, 26h FM, 28h CD, 2Eh line,
;;;; each a level of 4 bits a side (left in bits 7:4); 0Ah the microphone,
;;;; 0Ch the input, 0Eh the output (bit 1 stereo: the DSP's 8-bit transfers
;;;; alternate left and right; bit 5 the output filter, kept).
;;;;
;;;; The CT1745 (the SB16): 30h-35h master, voice (the DSP) and MIDI (the FM)
;;;; left and right, a level of 5 bits in bits 7:3, 2 dB a step from -62 dB
;;;; (0) to 0 dB (31); 36h-3Bh CD, line, microphone, PC speaker; 3Ch-47h
;;;; the switches, gains, AGC, treble and bass (kept, not applied: said
;;;; once); its 04h, 0Ah, 22h, 26h, 28h, 2Eh are the Pro's view of the same
;;;; levels (a 4-bit level n is the 5-bit level 2n + 1). 80h selects the IRQ
;;;; (bits 0-3: 2, 5, 7, 10), 81h the DMA channels (bits 0, 1, 3 the 8-bit
;;;; 0, 1, 3; bits 5-7 the 16-bit 5, 6, 7): written, they move the card;
;;;; 82h reads the IRQ's sources (bit 0 the 8-bit DMA's, 1 the 16-bit's, 2 the
;;;; MPU's).
;;;;
;;;; On the output: the DSP's frames x voice x master, the OPL's x FM (MIDI)
;;;; x master, each a Q15 gain (AUD-Q15: floored), summed, saturated. A
;;;; level's gain is 10^(-dB/20) x 32767, rounded, baked at transpile time
;;;; (*SB-GAIN*). The defaults are [SB16HW]'s *unverified*: the SB16's
;;;; master, voice and MIDI 24 (-14 dB), the Pro's 9 a side (4-bit).

(in-package :dev.audio.sb16)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun sb-gain-table ()
    (loop for v below 32 collect (round (* 32767 (expt 10d0 (/ (* -2 (- 31 v)) 20d0)))))))
(defmacro sb-gain-literal () `(make-array 32 :element-type '(signed-byte 32) :initial-contents ',(sb-gain-table)))
(declaim (type (simple-array (signed-byte 32) (32)) *sb-gain*))
(defparameter *sb-gain* (sb-gain-literal))

(defun mix-level (b reg)
  "the 5-bit level a register of the CT1745 holds (bits 7:3); before the SB16, the Pro's 4-bit nibble as 2n + 1"
  (declare (type sb b) (type u32 reg))
  (ash (aref (sb-mixreg b) reg) -3))

(defun sb-gain (b what side)
  "the Q15 gain of WHAT (0 the DSP, 1 the FM) on SIDE (0, 1), the master's with it, as two Q15 factors multiplied"
  (declare (type sb b) (type u32 what side))
  (let ((v (sb-version b)))
    (declare (type u32 v))
    (cond
      ((= v +sb-16+)
       (aud-q15 (aref *sb-gain* (mix-level b (+ #x30 side)))
                (aref *sb-gain* (mix-level b (+ (if (= what 0) #x32 #x34) side)))))
      ((>= v +sb-pro+)
       (let ((m (aref (sb-mixreg b) #x22)) (c (aref (sb-mixreg b) (if (= what 0) #x04 #x26))))
         (declare (type u32 m c))
         (aud-q15 (aref *sb-gain* (+ 1 (* 2 (if (= side 0) (ash m -4) (logand m #xF)))))
                  (aref *sb-gain* (+ 1 (* 2 (if (= side 0) (ash c -4) (logand c #xF))))))))
      (t 32767))))

(defun mixer-defaults (b)
  (declare (type sb b))
  (dotimes (k 256) (setf (aref (sb-mixreg b) k) 0))
  (if (= (sb-version b) +sb-16+)
      (progn
        (dotimes (k 6) (setf (aref (sb-mixreg b) (+ #x30 k)) #xC0))
        (setf (aref (sb-mixreg b) #x3C) #x1F (aref (sb-mixreg b) #x3D) #x15 (aref (sb-mixreg b) #x3E) #x0B)
        (loop for k from #x44 to #x47 do (setf (aref (sb-mixreg b) k) #x80)))
      (progn
        (setf (aref (sb-mixreg b) #x04) #x99 (aref (sb-mixreg b) #x22) #x99 (aref (sb-mixreg b) #x26) #x99)))
  nil)

(defun irq-bits (irq) (declare (type u32 irq)) (case irq (2 1) (9 1) (5 2) (7 4) (10 8) (t 0)))
(defun dma-bits (ch) (declare (type u32 ch)) (case ch (0 1) (1 2) (3 8) (5 #x20) (6 #x40) (7 #x80) (t 0)))

(defun pro-pair (b reg new)
  "the SB16's Pro view: register REG of the Pro (a nibble a side) and the CT1745's pair NEW, NEW + 1"
  (declare (type sb b) (type u32 reg new))
  (let ((v (aref (sb-mixreg b) reg)))
    (declare (type u32 v))
    (setf (aref (sb-mixreg b) new) (ash (+ 1 (* 2 (ash v -4))) 3)
          (aref (sb-mixreg b) (+ new 1)) (ash (+ 1 (* 2 (logand v #xF))) 3)))
  nil)

;;; The registers behind the index at 2x4h, from the Pro on. One with no line here keeps the byte written; the SB16's own
;;; are there only while it is one, and another card keeps that byte as any.
(defdevice mixer :size #x100 :width 8 :state (sb b :declared t)
  :rest (aref (sb-mixreg b) off) :rest-write ((setf (aref (sb-mixreg b) off) v)))

(defmacro def-pro-view (name reg pair)
  "the Pro's register REG: the SB16 reads it from the levels of its PAIR (left, right), and writes both"
  `(defdevreg mixer ,name ,reg :place (aref (sb-mixreg b) ,reg)
     :read (if (= (sb-version b) +sb-16+)
               (logior (ash (ash (aref (sb-mixreg b) ,pair) -4) 4) (ash (aref (sb-mixreg b) ,(+ pair 1)) -4))
               (aref (sb-mixreg b) ,reg))
     :write ((when (= (sb-version b) +sb-16+) (pro-pair b ,reg ,pair)))))

(defdevreg mixer reset #x00 :access :wo :keep 0 :write ((mixer-defaults b)))
(def-pro-view voice  #x04 #x32)
(def-pro-view master #x22 #x30)
(def-pro-view fm     #x26 #x34)
(defdevreg mixer cd   #x28 :place (aref (sb-mixreg b) #x28)
  :write ((when (= (sb-version b) +sb-16+) (pro-pair b #x28 #x36))))
(defdevreg mixer line #x2E :place (aref (sb-mixreg b) #x2E)
  :write ((when (= (sb-version b) +sb-16+) (pro-pair b #x2E #x38))))
;; the switches, gains, AGC, treble and bass: kept, not applied
(defdevreg mixer tone (#x3C :count 12 :stride 1) :place (aref (sb-mixreg b) (+ #x3C i))
  :write ((when (= (sb-version b) +sb-16+) (sb-refuse b 5 (+ #x3C i)))))
(defdevreg mixer irq-select #x80 :when (= (sb-version b) +sb-16+) :keep 0
  :read (logior #xF0 (irq-bits (isa-card-irq (sb-card b))))
  :write ((let ((irq (cond ((logbitp 0 v) 9) ((logbitp 1 v) 5) ((logbitp 2 v) 7) ((logbitp 3 v) 10) (t 0))))
            (declare (type u32 irq))
            (unless (= irq 0) (setf (isa-card-irq (sb-card b)) irq)))))
(defdevreg mixer dma-select #x81 :when (= (sb-version b) +sb-16+) :keep 0
  :read (logior (dma-bits (isa-card-dma (sb-card b))) (dma-bits (isa-card-dma16 (sb-card b))))
  :write ((cond ((logbitp 0 v) (setf (isa-card-dma (sb-card b)) 0))
                ((logbitp 1 v) (setf (isa-card-dma (sb-card b)) 1))
                ((logbitp 3 v) (setf (isa-card-dma (sb-card b)) 3))
                (t nil))
          (cond ((logbitp 5 v) (setf (isa-card-dma16 (sb-card b)) 5))
                ((logbitp 6 v) (setf (isa-card-dma16 (sb-card b)) 6))
                ((logbitp 7 v) (setf (isa-card-dma16 (sb-card b)) 7))
                (t nil))))
(defdevreg mixer irq-status #x82 :keep 0
  :read (if (= (sb-version b) +sb-16+) (logior #x40 (sb-irq-status b)) (aref (sb-mixreg b) #x82)))
(define-device-access mixer :read mixer-reg-read :write mixer-reg-write)

(defun mixer-read (b)
  (declare (type sb b))
  (if (< (sb-version b) +sb-pro+) #xFF (mixer-reg-read b (sb-mixidx b))))

(defun mixer-write (b v)
  (declare (type sb b) (type u32 v))
  (unless (< (sb-version b) +sb-pro+) (mixer-reg-write b (sb-mixidx b) (logand v #xFF)))
  nil)
