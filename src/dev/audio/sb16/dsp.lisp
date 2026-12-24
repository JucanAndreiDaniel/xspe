;;;; dsp.lisp - the Sound Blaster's DSP: reset, the command set of versions 1.05 to 4.05, its DMA, ADPCM, IRQs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One card of five models, chosen by the machine's option (-device sb16,
;;;; sbpro2, sbpro, sb2, sb1): the DSP's version (1.05, 2.01, 3.00, 3.02,
;;;; 4.05), its mixer (none, the CT1345 of the Pro, the CT1745 of the SB16),
;;;; its FM (an OPL2, two on the first Pro, an OPL3) and, on the SB16, the
;;;; 16-bit DMA channel and the MPU-401 UART. From [SB16HW] (Creative's
;;;; programming guide) and [86BOX] snd_sb_dsp.c for what a program sees.
;;;;
;;;; The DSP's ports, from the card's base 2x0h:
;;;;
;;;;   2x6h  write: a 1 then a 0 resets the DSP: its DMA stopped, its queue
;;;;         emptied, then AAh to read
;;;;   2xAh  read: the next byte of the DSP's answers (the last again when
;;;;         there is none)
;;;;   2xCh  write: a command, then its parameter bytes; read: the write
;;;;         buffer's status, bit 7 clear (ready): 7Fh (2Ah before the SB16)
;;;;   2xEh  read: bit 7 set when the DSP has a byte to read (FFh/7Fh; AAh/2Ah
;;;;         before the SB16); the read acknowledges the 8-bit IRQ (every IRQ
;;;;         before the SB16)
;;;;   2xFh  read: the SB16's acknowledge of the 16-bit IRQ
;;;;
;;;; The commands (parameter bytes in brackets), each refused by name before
;;;; the version that has it:
;;;;
;;;;   10h [v]        direct DAC: V is the output until the next
;;;;   14h [lo hi]    8-bit single-cycle DMA, LEN + 1 bytes, the IRQ at the end
;;;;   1Ch            8-bit auto-initialised DMA, blocks of 48h's size (2.01)
;;;;   16h 17h 74h 75h 76h 77h [lo hi]
;;;;                  2-, 4- and 2.6-bit ADPCM (the odd ones read a reference
;;;;                  byte first); 1Fh 7Dh 7Fh their auto-initialised forms
;;;;   20h 24h 2Ch 98h 99h, Bxh Cxh with bit 3: input; there is no input
;;;;                  device: the DMA writes silence at the rate (counted)
;;;;   38h [b]        MIDI out of a byte (to the MPU's MIDI out path)
;;;;   40h [tc]       the time constant: 1000000 / (256 - TC) Hz
;;;;   41h 42h [hi lo] the SB16's output and input rate in Hz
;;;;   48h [lo hi]    the auto-initialised block's size - 1
;;;;   80h [lo hi]    silence for LEN + 1 samples, then the 8-bit IRQ
;;;;   90h 91h        high-speed 8-bit DMA, auto-initialised and single (2.01)
;;;;   Bxh Cxh [mode lo hi]  the SB16's 16-bit (Bx, its 16-bit channel) and
;;;;                  8-bit (Cx) DMA: bit 2 auto-initialise, bit 3 input; the
;;;;                  mode's bit 4 signed, bit 5 stereo; LEN + 1 samples (a
;;;;                  stereo frame is two)
;;;;   D0h D4h D5h D6h  pause and continue 8-bit and 16-bit DMA
;;;;   D1h D3h D8h    speaker on, off, its status (FFh, 00h); on the SB16 the
;;;;                  speaker does not mute the DMA's output
;;;;   D9h DAh        the 16-bit and 8-bit auto-initialised DMA ends at the
;;;;                  end of its block
;;;;   E0h [b]        answers B's complement; E1h the version, two bytes
;;;;   E3h            the SB16's copyright string, then 0
;;;;   E4h [b] E8h    the test register written and read
;;;;   F2h F3h        an 8-bit and a 16-bit IRQ at once
;;;;
;;;; A command not in the list (the ASP's 0xh, E2h's DMA identification,
;;;; MIDI's read modes 30h-37h) is refused once by its number.
;;;;
;;;; Time: the DSP takes a sample (a frame of a stereo SB16 transfer) at each
;;;; tick of its rate, from the time the rate was set or the DMA started
;;;; (SB-CATCH-UP brings it to the machine's time before each access). At a
;;;; tick it reads the DMA (src/dev/bus/isa: ISADMA-READ), decodes the sample and
;;;; gives the output, the DAC's level, as a frame of its source (SB-DSP-SRC)
;;;; at the rate. The Pro's stereo (mixer 0Eh bit 1) is its 8-bit transfers
;;;; alternating left and right, a byte a tick. The 2-bit ADPCM table's entry
;;;; 21 is 6 in [86BOX] (from DOSBox), where 16 would make its row symmetric;
;;;; it is kept as [86BOX] has it *unverified*.
;;;;
;;;; Not described: the high-speed mode's refusal of commands until a reset
;;;; (here the DSP takes them), the DSP's busy time after a command, the
;;;; SB16's FIFO (the commands' bit 1).

(in-package :dev.audio.sb16)

(defconstant +sb-v1+ 1)     ; SB 1.x, DSP 1.05
(defconstant +sb-v2+ 2)     ; SB 2.0, DSP 2.01
(defconstant +sb-pro+ 3)    ; SB Pro, DSP 3.00, two OPL2s
(defconstant +sb-pro2+ 4)   ; SB Pro 2, DSP 3.02, an OPL3
(defconstant +sb-16+ 5)     ; SB16, DSP 4.05, an OPL3, the CT1745, an MPU-401

;; the DMA's formats
(defconstant +f-u8+ 0)
(defconstant +f-s8+ 1)
(defconstant +f-u8s+ 2)     ; stereo frames
(defconstant +f-s8s+ 3)
(defconstant +f-adpcm4+ 4)
(defconstant +f-adpcm26+ 5)
(defconstant +f-adpcm2+ 6)

(defmacro sb-arr (type n init) `(make-array ,n :element-type ',type :initial-element ,init))

(defstruct (sb (:conc-name sb-))
  (card (make-isa-card) :type isa-card)
  (version 5 :type u8)
  (opl (make-opl) :type opl)
  (dsp-src (make-aud-src) :type aud-src)
  (reset-latch 0 :type u8)
  (rq (sb-arr u8 64 0) :type (simple-array u8 (64)))
  (rhead 0 :type u32) (rn 0 :type u32) (rlast 0 :type u32)
  (cmd 0 :type u32) (need 0 :type u32) (nargs 0 :type u32)
  (args (sb-arr u8 4 0) :type (simple-array u8 (4)))
  (rate 0 :type u32) (block 2047 :type u32) (test 0 :type u8) (speaker 0 :type u8)
  ;; the 8-bit and 16-bit DMA
  (en8 0 :type u8) (auto8 0 :type u8) (fmt8 0 :type u8) (len8 0 :type s32) (autolen8 0 :type s32)
  (pause8 0 :type u8) (out8 1 :type u8) (exit8 0 :type u8)
  (en16 0 :type u8) (auto16 0 :type u8) (signed16 0 :type u8) (stereo16 0 :type u8) (len16 0 :type s32)
  (autolen16 0 :type s32) (pause16 0 :type u8) (out16 1 :type u8) (exit16 0 :type u8)
  ;; ADPCM
  (ref 0 :type s32) (stp 0 :type s32) (dat2 0 :type u32) (dacpos 0 :type u32)
  (silence -1 :type s32)
  (dac-l 0 :type s32) (dac-r 0 :type s32) (leftright 0 :type u8)
  (irq8 0 :type u8) (irq16 0 :type u8) (irqmpu 0 :type u8)
  ;; time: ticks of the rate since TBASE (the machine's time, in its HZ)
  (tbase 0 :type u64) (tdone 0 :type u64) (hz 1 :type u64) (frames 0 :type u64) (inputs 0 :type u64)
  ;; the mixer (mixer.lisp)
  (mixreg (sb-arr u8 256 0) :type (simple-array u8 (256)))
  (mixidx 0 :type u32)
  ;; the MPU-401 UART (mpu.lisp)
  (mpu-uart 0 :type u8) (mpu-ack 0 :type u32)
  (midi (sb-arr u8 256 0) :type (simple-array u8 (256)))
  (midi-head 0 :type u32) (midi-n 0 :type u32) (midi-count 0 :type u64)
  (refused 0 :type u64))

(defun sb-dsp-rate (b) (declare (type sb b)) (sb-rate b))
(defun sb-irq-status (b) (declare (type sb b)) (logior (sb-irq8 b) (ash (sb-irq16 b) 1) (ash (sb-irqmpu b) 2)))

(defun sb-refuse (b bit what)
  "the reason BIT (0-63) said once: WHAT names it, a command's number when BIT is 0-15 ... (see the callers)"
  (declare (type sb b) (type u32 bit what))
  (unless (logbitp bit (sb-refused b))
    (setf (sb-refused b) (logior (sb-refused b) (ash 1 bit)))
    (case bit
      (0 (say 0 "sb: DSP command " (hex what 2) " is not described: refused"))
      (1 (say 0 "sb: DSP command " (hex what 2) " is not in this model's DSP: refused"))
      (2 (say 1 "sb: an input transfer: there is no input device, the DMA writes silence"))
      (3 (say 0 "sb: the MPU-401's intelligent mode (command " (hex what 2) ") is not described: refused"))
      (4 (say 1 "sb: MIDI out has no synthesizer yet: its bytes are counted"))
      (6 (say 0 "sb: the first Pro's right OPL2 (2x2h, 2x3h) is not described: its writes are dropped"))
      (t (say 0 "sb: mixer register " (hex what 2) " is kept and not applied to the output"))))
  nil)

;;; ---- the read queue ------------------------------------------------------------------------------------

(defun rq-put (b v)
  (declare (type sb b) (type u32 v))
  (when (< (sb-rn b) 64)
    (setf (aref (sb-rq b) (logand (+ (sb-rhead b) (sb-rn b)) 63)) (logand v #xFF) (sb-rn b) (+ (sb-rn b) 1)))
  nil)

(defun rq-get (b)
  "the next byte to read at 2xAh: the last one again when there is none"
  (declare (type sb b))
  (when (> (sb-rn b) 0)
    (setf (sb-rlast b) (aref (sb-rq b) (sb-rhead b)) (sb-rhead b) (logand (+ (sb-rhead b) 1) 63) (sb-rn b) (- (sb-rn b) 1)))
  (sb-rlast b))

;;; ---- the 8-bit DMA's sample formats -----------------------------------------------------------------------
;; A row for each. :PCM is the function that makes a byte an s16 sample, :SIDES 2 a stereo frame a tick. ADPCM ([86BOX], from
;; DOSBox: Creative's steps) has codes of :BITS bits, the byte's high bits first: the top bit is the sign, the rest N the
;; size. The first step adds N, each of :STEPS after it that many times 2N + 1; N = 0 goes a step back, N >= :UP a step on.
;; :AS (INDEX VALUE) is the entry that does not follow.
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *sb-formats*
    '((+f-u8+ :pcm u8-s16 :sides 1)
      (+f-s8+ :pcm s8-s16 :sides 1)
      (+f-u8s+ :pcm u8-s16 :sides 2)
      (+f-s8s+ :pcm s8-s16 :sides 2)
      (+f-adpcm4+ :bits 4 :steps (1 2 4) :up 5 :scale *sb-scale4* :adjust *sb-adjust4*)
      (+f-adpcm26+ :bits 3 :steps (1 2 4 5) :up 3 :scale *sb-scale26* :adjust *sb-adjust26*)
      (+f-adpcm2+ :bits 2 :steps (1 2 4 8 16) :up 1 :as (20 6) :scale *sb-scale2* :adjust *sb-adjust2*)))

  (defun codes-a-byte (bits) (ceiling 8 bits))  ; of 3 bits the third has a 0 below its two

  (defun adpcm-tables (&key bits steps up as &allow-other-keys)
    "by a step's first index plus the code: what is added to the reference, and to the index -> two lists"
    (let ((codes (ash 1 bits)) (scale nil) (adjust nil))
      (dotimes (i (* codes (+ 1 (length steps))))
        (let* ((n (logand i (- (ash codes -1) 1))) (step (floor i codes))
               (size (if (= step 0) n (* (nth (- step 1) steps) (+ (* 2 n) 1)))))
          (push (cond ((eql i (first as)) (second as)) ((logbitp (- bits 1) i) (- size)) (t size)) scale)
          (push (cond ((and (= n 0) (>= step 1)) (- codes)) ((and (>= n up) (< step (length steps))) codes) (t 0)) adjust)))
      (list (reverse scale) (reverse adjust)))))

(defmacro define-adpcm-tables ()
  `(progn
     ,@(loop for (nil . row) in *sb-formats*
             when (getf row :bits)
               append (loop for name in (list (getf row :scale) (getf row :adjust))
                            for table in (apply #'adpcm-tables row)
                            collect `(declaim (type (simple-array (signed-byte 32) (,(length table))) ,name))
                            collect `(defparameter ,name
                                       (make-array ,(length table) :element-type '(signed-byte 32) :initial-contents ',table))))))
(define-adpcm-tables)

;; (by-format F :PCM MAKE :ADPCM MAKE): what MAKE, a function here or a macro, gives for the row of the format F
(defmacro by-format (f &key pcm adpcm)
  `(cond ,@(loop for ((name . row) . more) on *sb-formats*
                 collect `(,(if more `(= ,f ,name) t) (,(if (getf row :pcm) pcm adpcm) ,@row)))))

;;; ---- the DMA ----------------------------------------------------------------------------------------------

(defun sb-dma8 (b dma)
  "a byte from the card's 8-bit channel, or +ISADMA-NONE+"
  (declare (type sb b) (type isadma dma))
  (let ((v (isadma-read dma (isa-card-dma (sb-card b)))))
    (declare (type u32 v))
    (if (= v +isadma-none+) v (logand v #xFF))))

(defun sb-dma16 (b dma)
  "a word from the SB16's 16-bit channel (its 8-bit one when they are the same: two bytes), or +ISADMA-NONE+"
  (declare (type sb b) (type isadma dma))
  (let ((ch (isa-card-dma16 (sb-card b))))
    (declare (type u32 ch))
    (if (< ch 4)
        (let ((lo (isadma-read dma ch)))
          (declare (type u32 lo))
          (if (= lo +isadma-none+) lo
              (let ((hi (isadma-read dma ch)))
                (declare (type u32 hi))
                (if (= hi +isadma-none+) hi (logior (logand lo #xFF) (ash (logand hi #xFF) 8))))))
        (let ((v (isadma-read dma ch)))
          (declare (type u32 v))
          (if (= v +isadma-none+) v (logand v #xFFFF))))))

(defun pro-stereo-p (b)
  (declare (type sb b))
  (and (or (= (sb-version b) +sb-pro+) (= (sb-version b) +sb-pro2+)) (logbitp 1 (aref (sb-mixreg b) #x0E))))

(defun put-mono (b s)
  "an 8-bit transfer's sample S (s16): both sides, or the next side in the Pro's stereo"
  (declare (type sb b) (type s32 s))
  (if (pro-stereo-p b)
      (progn (if (= (sb-leftright b) 0) (setf (sb-dac-l b) s) (setf (sb-dac-r b) s))
             (setf (sb-leftright b) (logxor (sb-leftright b) 1)))
      (setf (sb-dac-l b) s (sb-dac-r b) s))
  nil)

(defun u8-s16 (v) (declare (type u32 v)) (ash (- (logand v #xFF) 128) 8))
(defun s8-s16 (v) (declare (type u32 v)) (ash (sext 8 (logand v #xFF)) 8))

;; BODY with V, what READ takes from the DMA, unless the channel gives none
(defmacro with-dma ((v read) &body body)
  `(let ((,v (,read b dma)))
     (declare (type u32 ,v))
     (unless (= ,v +isadma-none+) ,@body)))

(defmacro pcm-tick (&key pcm sides)
  (if (= sides 1)
      `(with-dma (v sb-dma8)
         (put-mono b (,pcm v))
         (setf (sb-len8 b) (- (sb-len8 b) 1)))
      `(with-dma (l sb-dma8)
         (with-dma (r sb-dma8)
           (setf (sb-dac-l b) (,pcm l) (sb-dac-r b) (,pcm r) (sb-len8 b) (- (sb-len8 b) 2))))))

(defmacro adpcm-tick (&key bits steps scale adjust &allow-other-keys)
  "the next code of the byte read last, through the step and the reference; the next byte when its codes are used up"
  `(let* ((code (logand (ash (sb-dat2 b) (- (* ,bits (+ (sb-dacpos b) 1)) 8)) ,(- (ash 1 bits) 1)))
          (i (max 0 (min ,(- (ash (+ 1 (length steps)) bits) 1) (+ code (sb-stp b))))))
     (declare (type u32 code) (type s32 i))
     ;; the step is a signed byte: [86BOX]'s (int8_t)((step + adjust) & 0xff)
     (setf (sb-ref b) (max 0 (min 255 (+ (sb-ref b) (aref ,scale i))))
           (sb-stp b) (sext 8 (logand (+ (sb-stp b) (aref ,adjust i)) #xFF)))
     (put-mono b (u8-s16 (sb-ref b)))
     (setf (sb-dacpos b) (+ (sb-dacpos b) 1))
     (when (>= (sb-dacpos b) ,(codes-a-byte bits))
       (setf (sb-dacpos b) 0)
       (with-dma (v sb-dma8) (setf (sb-dat2 b) v))
       (setf (sb-len8 b) (- (sb-len8 b) 1)))))

;; the end of a block of the DMA of WIDTH bits, 8 or 16: again if it is auto-initialised and not told to end, and the IRQ
(defmacro block-end (width)
  (flet ((slot (name) `(,(intern (format nil "SB-~A~D" name width) :dev.audio.sb16) b)))
    `(when (< ,(slot "LEN") 0)
       (if (and (= ,(slot "AUTO") 1) (= ,(slot "EXIT") 0))
           (setf ,(slot "LEN") ,(slot "AUTOLEN"))
           (setf ,(slot "EN") 0 ,(slot "EXIT") 0))
       (setf ,(slot "IRQ") 1))))

(defun tick8 (b dma)
  "one tick of the 8-bit DMA: a sample read, decoded and made the output"
  (declare (type sb b) (type isadma dma))
  (let ((f (sb-fmt8 b)))
    (declare (type u32 f))
    (if (= (sb-out8 b) 0)
        (unless (= (isadma-write dma (isa-card-dma (sb-card b)) (if (= f +f-s8+) 0 #x80)) +isadma-none+)
          (setf (sb-len8 b) (- (sb-len8 b) 1) (sb-inputs b) (+ (sb-inputs b) 1)))
        (by-format f :pcm pcm-tick :adpcm adpcm-tick)))
  (block-end 8)
  nil)

(defun tick16 (b dma)
  "one tick of the SB16's 16-bit DMA"
  (declare (type sb b) (type isadma dma))
  (let ((sides (if (= (sb-stereo16 b) 1) 2 1)) (bias (if (= (sb-signed16 b) 1) 0 #x8000)))
    (declare (type u32 sides bias))
    (if (= (sb-out16 b) 0)
        (dotimes (k sides)
          (unless (= (isadma-write dma (isa-card-dma16 (sb-card b)) bias) +isadma-none+)
            (setf (sb-len16 b) (- (sb-len16 b) 1) (sb-inputs b) (+ (sb-inputs b) 1))))
        (with-dma (l sb-dma16)
          (let ((r (if (= sides 2) (sb-dma16 b dma) l)))
            (declare (type u32 r))
            (unless (= r +isadma-none+)
              (setf (sb-dac-l b) (sext 16 (logxor l bias)) (sb-dac-r b) (sext 16 (logxor r bias))
                    (sb-len16 b) (- (sb-len16 b) (the s32 sides))))))))
  (block-end 16)
  nil)

(defun dsp-tick (b dma)
  "one tick of the DSP's rate: silence, the 8-bit or the 16-bit transfer; then its output frame"
  (declare (type sb b) (type isadma dma))
  (cond ((>= (sb-silence b) 0)
         (setf (sb-dac-l b) 0 (sb-dac-r b) 0 (sb-silence b) (- (sb-silence b) 1))
         (when (< (sb-silence b) 0) (setf (sb-irq8 b) 1)))
        ((and (= (sb-en8 b) 1) (= (sb-pause8 b) 0)) (tick8 b dma))
        ((and (= (sb-en16 b) 1) (= (sb-pause16 b) 0)) (tick16 b dma))
        (t nil))
  (setf (sb-frames b) (+ (sb-frames b) 1))
  (if (and (= (sb-speaker b) 0) (< (sb-version b) +sb-16+))
      (aud-src-frame (sb-dsp-src b) 0 0)
      (aud-src-frame (sb-dsp-src b) (sb-dac-l b) (sb-dac-r b)))
  nil)

(defun dsp-catch-up (b dma now)
  "the DSP's ticks up to the machine's time NOW"
  (declare (type sb b) (type isadma dma) (type u64 now))
  (when (and (> (sb-rate b) 0) (> now (sb-tbase b)))
    (let ((due (floor (* (- now (sb-tbase b)) (sb-rate b)) (sb-hz b))))
      (declare (type u64 due))
      (loop while (< (sb-tdone b) due) do
        (dsp-tick b dma)
        (setf (sb-tdone b) (+ (sb-tdone b) 1)))))
  nil)

(defun dsp-retime (b now)
  "the DSP's ticks counted from NOW (its rate changed, or a transfer starts)"
  (declare (type sb b) (type u64 now))
  (setf (sb-tbase b) now (sb-tdone b) 0)
  (when (> (sb-rate b) 0) (aud-src-rate (sb-dsp-src b) (sb-rate b)))
  nil)

;; the ticks of N bytes
(defmacro pcm-ticks (&key sides &allow-other-keys) (if (= sides 1) 'n '(ash (+ n 1) -1)))
(defmacro adpcm-ticks (&key bits &allow-other-keys) `(* ,(codes-a-byte bits) n))

(defun dsp-next (b)
  "the DSP's ticks to its next IRQ (#xFFFFFFFF: none coming)"
  (declare (type sb b))
  (cond ((= (sb-rate b) 0) #xFFFFFFFF)
        ((>= (sb-silence b) 0) (+ (sb-silence b) 1))
        ((and (= (sb-en8 b) 1) (= (sb-pause8 b) 0))
         (let ((f (sb-fmt8 b)) (n (+ (sb-len8 b) 1)))
           (declare (type u32 f) (type s32 n))
           ;; a block shorter than what its start took (ADPCM's reference and first code byte) ends at the next tick
           (max 1 (if (= (sb-out8 b) 0) n (by-format f :pcm pcm-ticks :adpcm adpcm-ticks)))))
        ((and (= (sb-en16 b) 1) (= (sb-pause16 b) 0))
         (if (= (sb-stereo16 b) 1) (ash (+ (sb-len16 b) 2) -1) (+ (sb-len16 b) 1)))
        (t #xFFFFFFFF)))

;;; ---- the commands -----------------------------------------------------------------------------------------

(defun dsp-version-word (b)
  (declare (type sb b))
  (case (sb-version b) (1 #x105) (2 #x201) (3 #x300) (4 #x302) (t #x405)))

(defun cmd-args (b c)
  "the parameter bytes of command C, or 255: not this DSP's command"
  (declare (type sb b) (type u32 c))
  (let ((v (sb-version b)))
    (declare (type u32 v))
    (cond ((or (= c #x10) (= c #x38) (= c #x40) (= c #xE0) (= c #xE4)) 1)
          ((or (= c #x14) (= c #x16) (= c #x17) (= c #x24) (= c #x74) (= c #x75) (= c #x76) (= c #x77) (= c #x80)) 2)
          ((or (= c #x48)) (if (>= v +sb-v2+) 2 255))
          ((or (= c #x41) (= c #x42)) (if (= v +sb-16+) 2 255))
          ((and (>= c #xB0) (<= c #xCF)) (if (= v +sb-16+) 3 255))
          ((or (= c #x1C) (= c #x1F) (= c #x2C) (= c #x7D) (= c #x7F) (= c #x90) (= c #x91) (= c #x98) (= c #x99))
           (if (>= v +sb-v2+) 0 255))
          ((or (= c #x20) (= c #xD0) (= c #xD1) (= c #xD3) (= c #xD4) (= c #xD8) (= c #xDA) (= c #xE1) (= c #xE8)
               (= c #xF2)) 0)
          ((or (= c #xD5) (= c #xD6) (= c #xD9) (= c #xE3) (= c #xF3) (= c #x45) (= c #x47)) (if (= v +sb-16+) 0 255))
          (t 254))))

(defun start8 (b now fmt len auto out)
  "the 8-bit DMA started: FMT, LEN + 1 samples (or bytes of ADPCM), auto-initialised or not, output or input"
  (declare (type sb b) (type u64 now) (type u32 fmt auto out) (type s32 len))
  (setf (sb-en16 b) 0 (sb-en8 b) 1 (sb-fmt8 b) fmt (sb-len8 b) len (sb-autolen8 b) len (sb-auto8 b) auto
        (sb-out8 b) out (sb-pause8 b) 0 (sb-exit8 b) 0 (sb-dacpos b) 0 (sb-leftright b) 0 (sb-silence b) -1)
  (when (= out 0) (sb-refuse b 2 0))
  (dsp-retime b now)
  nil)

(defun start16 (b now signed stereo len auto out)
  (declare (type sb b) (type u64 now) (type u32 signed stereo auto out) (type s32 len))
  (setf (sb-en8 b) 0 (sb-en16 b) 1 (sb-signed16 b) signed (sb-stereo16 b) stereo (sb-len16 b) len
        (sb-autolen16 b) len (sb-auto16 b) auto (sb-out16 b) out (sb-pause16 b) 0 (sb-exit16 b) 0 (sb-silence b) -1)
  (when (= out 0) (sb-refuse b 2 0))
  (dsp-retime b now)
  nil)

(defun start-adpcm (b dma now fmt len auto ref)
  "ADPCM started: with REF its first byte is the reference; the first code byte read at once"
  (declare (type sb b) (type isadma dma) (type u64 now) (type u32 fmt auto ref) (type s32 len))
  (when (= ref 1)
    (let ((v (sb-dma8 b dma)))
      (declare (type u32 v))
      (unless (= v +isadma-none+) (setf (sb-ref b) v)))
    (setf (sb-stp b) 0))
  (start8 b now fmt len auto 1)
  (let ((v (sb-dma8 b dma)))
    (declare (type u32 v))
    (unless (= v +isadma-none+) (setf (sb-dat2 b) v)))
  (setf (sb-len8 b) (- (sb-len8 b) (if (= ref 1) 2 1)))
  nil)

;; "COPYRIGHT (C) CREATIVE TECHNOLOGY LTD, 1992." ([86BOX]), the SB16's answer to E3h
(defparameter *sb-copyright*
  (make-array 44 :element-type '(unsigned-byte 8)
                 :initial-contents '(67 79 80 89 82 73 71 72 84 32 40 67 41 32 67 82 69 65 84 73 86 69 32 84 69 67 72 78 79 76 79 71 89 32 76 84 68 44 32 49 57 57 50 46)))
(declaim (type (simple-array (unsigned-byte 8) (44)) *sb-copyright*))

(defun dsp-exec (b dma now)
  "the command SB-CMD with its parameter bytes SB-ARGS"
  (declare (type sb b) (type isadma dma) (type u64 now))
  (let* ((c (sb-cmd b)) (a0 (aref (sb-args b) 0)) (a1 (aref (sb-args b) 1)) (a2 (aref (sb-args b) 2))
         (len01 (logior a0 (ash a1 8))))
    (declare (type u32 c a0 a1 a2 len01))
    (cond
      ((= c #x10) (put-mono b (u8-s16 a0)))
      ((= c #x14) (start8 b now +f-u8+ len01 0 1))
      ((= c #x91) (start8 b now +f-u8+ (sb-block b) 0 1))
      ((or (= c #x1C) (= c #x90)) (start8 b now +f-u8+ (sb-block b) 1 1))
      ((= c #x24) (start8 b now +f-u8+ len01 0 0))
      ((= c #x99) (start8 b now +f-u8+ (sb-block b) 0 0))
      ((or (= c #x2C) (= c #x98)) (start8 b now +f-u8+ (sb-block b) 1 0))
      ((= c #x20) (rq-put b #x80))
      ((or (= c #x74) (= c #x75)) (start-adpcm b dma now +f-adpcm4+ len01 0 (logand c 1)))
      ((or (= c #x76) (= c #x77)) (start-adpcm b dma now +f-adpcm26+ len01 0 (logand c 1)))
      ((or (= c #x16) (= c #x17)) (start-adpcm b dma now +f-adpcm2+ len01 0 (logand c 1)))
      ((= c #x7D) (start-adpcm b dma now +f-adpcm4+ (sb-block b) 1 1))
      ((= c #x7F) (start-adpcm b dma now +f-adpcm26+ (sb-block b) 1 1))
      ((= c #x1F) (start-adpcm b dma now +f-adpcm2+ (sb-block b) 1 1))
      ((= c #x38) (midi-out b a0))
      ((= c #x40)
       (setf (sb-rate b) (floor 1000000 (- 256 a0)))
       (dsp-retime b now))
      ((= c #x41) (setf (sb-rate b) (max 5000 (min 45000 (logior (ash a0 8) a1)))) (dsp-retime b now))
      ((= c #x42) nil)                                   ; the input rate: no input device
      ((= c #x48) (setf (sb-block b) len01))
      ((= c #x80) (setf (sb-silence b) len01) (dsp-retime b now))
      ((and (>= c #xB0) (<= c #xCF))
       (let ((auto (ldb (byte 1 2) c)) (out (- 1 (ldb (byte 1 3) c))) (signed (ldb (byte 1 4) a0))
             (stereo (ldb (byte 1 5) a0)) (len (logior a1 (ash a2 8))))
         (declare (type u32 auto out signed stereo len))
         (if (< c #xC0)
             (start16 b now signed stereo len auto out)
             (start8 b now (+ (if (= signed 1) 1 0) (if (= stereo 1) 2 0)) len auto out))))
      ((= c #xD0) (setf (sb-pause8 b) 1))
      ((= c #xD4) (setf (sb-pause8 b) 0))
      ((= c #xD5) (setf (sb-pause16 b) 1))
      ((= c #xD6) (setf (sb-pause16 b) 0))
      ((= c #xD1) (setf (sb-speaker b) 1))
      ((= c #xD3) (setf (sb-speaker b) 0))
      ((= c #xD8) (rq-put b (if (= (sb-speaker b) 1) #xFF 0)))
      ((= c #xD9) (setf (sb-exit16 b) 1))
      ((= c #xDA) (setf (sb-exit8 b) 1))
      ((= c #x45) (setf (sb-exit8 b) 0))
      ((= c #x47) (setf (sb-exit16 b) 0))
      ((= c #xE0) (rq-put b (logxor a0 #xFF)))
      ((= c #xE1) (let ((w (dsp-version-word b))) (declare (type u32 w)) (rq-put b (ash w -8)) (rq-put b (logand w #xFF))))
      ((= c #xE3) (dotimes (k 44) (rq-put b (aref *sb-copyright* k))) (rq-put b 0))
      ((= c #xE4) (setf (sb-test b) a0))
      ((= c #xE8) (rq-put b (sb-test b)))
      ((= c #xF2) (setf (sb-irq8 b) 1))
      ((= c #xF3) (setf (sb-irq16 b) 1))
      (t nil)))
  nil)

(defun dsp-reset (b)
  "the DSP's reset: transfers stopped, the queue emptied, AAh to read"
  (declare (type sb b))
  (setf (sb-en8 b) 0 (sb-en16 b) 0 (sb-silence b) -1 (sb-rhead b) 0 (sb-rn b) 0 (sb-need b) 0 (sb-nargs b) 0
        (sb-irq8 b) 0 (sb-irq16 b) 0 (sb-speaker b) (if (= (sb-version b) +sb-16+) 1 0) (sb-dac-l b) 0 (sb-dac-r b) 0
        (sb-block b) 2047 (sb-ref b) #x80 (sb-stp b) 0)
  (rq-put b #xAA)
  nil)

(defun dsp-write (b dma now v)
  "a byte V written to 2xCh: a command or its next parameter"
  (declare (type sb b) (type isadma dma) (type u64 now) (type u32 v))
  (if (> (sb-need b) 0)
      (progn
        (setf (aref (sb-args b) (sb-nargs b)) (logand v #xFF) (sb-nargs b) (+ (sb-nargs b) 1) (sb-need b) (- (sb-need b) 1))
        (when (= (sb-need b) 0) (dsp-exec b dma now)))
      (let ((n (cmd-args b (logand v #xFF))))
        (declare (type u32 n))
        (cond ((= n 254) (sb-refuse b 0 v))
              ((= n 255) (sb-refuse b 1 v))
              (t (setf (sb-cmd b) (logand v #xFF) (sb-nargs b) 0 (sb-need b) n)
                 (when (= n 0) (dsp-exec b dma now))))))
  nil)
