;;;; spu2.lisp - the SPU2: two cores of 24 voices (src/dev/spu), their mix, 2 MiB of sound RAM, transfers, the interrupt.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PS2TEK] "SPU2 AutoDMA"; [PCSX2] pcsx2/SPU2 (regs.h, defs.h, spu2sys.cpp,
;;;; Dma.cpp, spu2.cpp: read, not copied); [PS2SDK] iop/sound/libsd (voice.c,
;;;; freesd.c, block.c, spu2regs.h) and common/include/libsd-common.h for how
;;;; the IOP drives it.
;;;;
;;;; - The registers: 2 KiB of 16-bit registers, core 0's at 000h-3FFh and
;;;;   core 1's at 400h-75Fh, the common ones (master volumes, S/PDIF, its
;;;;   interrupt flags) at 760h-7FFh. Each core: ATTR at 19Ah (bit 6 the
;;;;   interrupt's enable, bits 4-5 the transfer mode: 1 by hand, 2 a DMA
;;;;   write, 3 a DMA read), IRQA at 19Ch/19Eh and TSA at 1A8h/1AAh (high and
;;;;   low halves of a 20-bit address in halfwords), STD at 1ACh (the
;;;;   transfer port), ADMAS at 1B0h, STATX at 344h. A register keeps what is
;;;;   written; the ones below act on it.
;;;; - The sound RAM: 2 MiB, 2^20 halfwords. A halfword written to STD goes
;;;;   to TSA, which steps (the manual transfer libsd waits on with STATX.10,
;;;;   which it finds clear: here the port takes each halfword at once).
;;;; - DMA, the IOP's channel 4 for core 0 and 7 for core 1: a write takes the
;;;;   halfwords from IOP memory to TSA on, a read gives them back; TSA steps.
;;;;   STATX.10 is set while a DMA runs; at its end STATX.7, DMA ready, is set
;;;;   again when ATTR asks for DMA. A write of ATTR that turns DMA off clears
;;;;   STATX.7 unless a DMA runs; one that turns it on sets it ([PCSX2]
;;;;   spu2sys.cpp's ATTR, Dma.cpp, spu2.cpp's interruptDMA4/7). A plain DMA
;;;;   moves its data at once here.
;;;; - AutoDMA (ADMAS bit 0 for core 0, bit 1 for core 1): DMA writes go to the
;;;;   core's input double buffer (MEMIN) in blocks of 512 halfwords, the first
;;;;   256 to the left buffer, the rest to the right one (2000h + 400h core +
;;;;   100h half, the right ones 200h above), one block a free half ([PS2TEK]
;;;;   "SPU2 AutoDMA"). The half being played frees after 256 samples (48 kHz)
;;;;   and the other plays next, so a DMA of more blocks than free halves ends
;;;;   as they free: the pace is this description's own reading of "double-
;;;;   buffered" *(unverified: no source at hand gives when a half frees)*.
;;;;   Writing ADMAS without the core's bit stops it: its halves free, a DMA
;;;;   waiting on them ends. The block playing is the core's sound data
;;;;   input, a sample each sample (the mix, below).
;;;; - The interrupt: a transfer's halfword at a core's IRQA, with its ATTR.6,
;;;;   sets the core's bit in IRQINFO (7C2h: 4 for core 0, 8 for core 1) and
;;;;   raises the SPU2's line, once until ATTR.6 is cleared, which clears the bit
;;;;   ([PCSX2] spu2sys.cpp's SetIrqCall and ATTR; [PS2SDK] freesd.c's
;;;;   Spu2Interrupt reads IRQINFO and clears ATTR.6 so). [PCSX2]'s DMA meets
;;;;   an IRQA strictly inside its span only, and raises the line at the next
;;;;   sample; here every halfword moved counts, the first too, and the line
;;;;   rises at once *(unverified which the hardware does)*.
;;;; - The voices: each core has a bank of src/dev/spu's 24 (the PS1's voice:
;;;;   ADPCM blocks, the Gaussian table, the ADSR, pitch modulation, noise),
;;;;   run a sample at a time, 48 kHz, whether keyed on or not. A voice's
;;;;   registers ([PCSX2] regs.h, [PS2SDK] spu2regs.h): VOLL, VOLR, PITCH,
;;;;   ADSR1, ADSR2, ENVX, VOLXL, VOLXR at 16 bytes a voice from the core's
;;;;   000h (ENVX reads the envelope, VOLXL and VOLXR the volumes' levels);
;;;;   its addresses, 20 bits in halfwords, high half first, at 1C0h + 12
;;;;   bytes a voice: SSA (the start), LSAX (the repeat address, read and
;;;;   written), NAX (where it reads: its block's address + 1 + a halfword
;;;;   every four samples played, as [PCSX2]'s NextA runs; a write of NAX is
;;;;   refused, said once). PMON (180h), NON (184h), KON (1A0h) and KOFF
;;;;   (1A4h) hold voices 0-15 in their first halfword, 16-23 in the second.
;;;;   KON keys a voice on at SSA's block at once ([PCSX2] starts it two
;;;;   samples later); ENDX (340h) reads the voices that met a loop end, a
;;;;   write of a half clears that half ([PCSX2] spu2sys.cpp). The noise
;;;;   clock is ATTR's bits 8-13, taken as the PS1's shift and step
;;;;   *(unverified: [PCSX2] has a generator of another form)*.
;;;; - A voice's read of a block touches its eight halfwords: the interrupt
;;;;   of a core whose IRQA is one of them. [PCSX2] meets them a halfword
;;;;   every four samples; here all come with the block's first sample, up to
;;;;   24 samples early *(this description's reading: the bank reads a block
;;;;   whole)*. A repeat address written through LSAX is replaced by the
;;;;   next block with the loop start flag, as on the PS1 *([PCSX2] keeps
;;;;   the written one until the next key on; unverified)*.
;;;; - The mix, a sample ([PCSX2] Mixer.cpp's spu2Mix and V_Core::Mix, read
;;;;   for the order and the gates): a voice's output times its volumes'
;;;;   levels, summed for the voices VMIXL and VMIXR (188h, 190h) name; MMIX
;;;;   (198h) gates what goes on: the voices (bits 11 and 10, left and
;;;;   right), the core's sound data input (7 and 6: AutoDMA's block playing,
;;;;   times BVOL; its read touches the two halfwords, as a transfer's)
;;;;   and the external input (3 and 2). The sum, clamped, times
;;;;   the master volume MVOL. Core 0's output is core 1's external input,
;;;;   times AVOL; core 1's output is the SPU2's, a stereo frame a sample in
;;;;   SPU2-OUT, which the machine takes 256 at a time. MMIX resets to FF0h
;;;;   and FFCh ([PCSX2]: "PS2 confirmed").
;;;; - The capture areas ([PCSX2] Mixer.cpp: MixVoice, V_Core::Mix, spu2Mix):
;;;;   each sample the SPU2 writes, at a position that counts 0 to 1FFh,
;;;;   the output of each core's voices 1 and 3 (400h and 600h, core 1's at
;;;;   C00h and E00h), core 0's output left and right (800h, A00h), and each
;;;;   core's voices' mixes: dry left and right (1000h and 1200h; core 1's
;;;;   1800h and 1A00h) and wet, the voices VMIXEL and VMIXER name (1400h
;;;;   and 1600h; 1C00h and 1E00h). A write there at a core's IRQA raises its
;;;;   interrupt as a transfer's does: with IRQA in a capture area a driver
;;;;   has an interrupt every 512 samples, and with four addresses in turn
;;;;   one every 128.
;;;; Not described yet: the effects (the wet mix is captured and goes no
;;;; further, MMIX's wet bits and EVOL are kept), ATTR's mute bit, S/PDIF.
;;;;
;;;; The machine maps the registers, gives each channel's DMA to SPU2-DMA-START,
;;;; moves the SPU2's time in samples (SPU2-ADVANCE, at most the frames
;;;; SPU2-OUT has room for; SPU2-TO-EVENT), and takes the DMA ends, the
;;;; interrupts and the frames (SPU2-TAKE-DMA-ENDS, SPU2-TAKE-IRQ, SPU2-OUT).

(in-package :dev.spu2)

(defconstant +spu2-never+ #xFFFFFFFF)
(defconstant +spu2-ram-words+ #x100000)

(defstruct (spu2 (:conc-name spu2-))
  (ram (make-array #x100000 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (1048576)))
  (regs (make-array #x400 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (1024)))
  (tsa (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (2)))
  ;; AutoDMA, a core each: the halves holding a block (a bit each), the half playing and the samples it has
  ;; left (0: none plays), the half the next block fills, and a DMA waiting for a free half (its flat source and
  ;; the halfwords left)
  (filled (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (2)))
  (play (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (2)))
  (left (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (2)))
  (fill (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (2)))
  (src (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (2)))
  (pending (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0) :type (simple-array (unsigned-byte 32) (2)))
  (irq 0 :type (unsigned-byte 32))         ; the cores whose interrupt came, a bit each
  (dma-ends 0 :type (unsigned-byte 32))    ; the cores whose waiting DMA ended, a bit each
  ;; the voices, a bank a core
  (voices0 (make-spu-voices) :type spu-voices)
  (voices1 (make-spu-voices) :type spu-voices)
  ;; a core's voices' mixes this sample, dry and wet, and its sound data input, left and right
  (mixl 0 :type (signed-byte 32))
  (mixr 0 :type (signed-byte 32))
  (wetl 0 :type (signed-byte 32))
  (wetr 0 :type (signed-byte 32))
  (inl 0 :type (signed-byte 32))
  (inr 0 :type (signed-byte 32))
  (cap 0 :type (unsigned-byte 32))         ; the capture areas' position, 0-1FFh
  ;; the output: stereo frames, left then right, 256 at most until the machine takes them (sets OUT-N to 0)
  (out (make-array 512 :element-type '(signed-byte 16) :initial-element 0) :type (simple-array (signed-byte 16) (512)))
  (out-n 0 :type (unsigned-byte 32))
  (said 0 :type (unsigned-byte 32)))       ; what was refused and said, a bit each

;; registers, by their halfword index: a core's at its base (0 or 200h) + these
(defconstant +r-pmon+ #xC0)              ; two halfwords each: voices 0-15, then 16-23
(defconstant +r-non+ #xC2)
(defconstant +r-vmixl+ #xC4)
(defconstant +r-vmixel+ #xC6)
(defconstant +r-vmixr+ #xC8)
(defconstant +r-vmixer+ #xCA)
(defconstant +r-mmix+ #xCC)
(defconstant +r-attr+ #xCD)
(defconstant +r-kon+ #xD0)
(defconstant +r-koff+ #xD2)
(defconstant +r-voice-addr+ #xE0)        ; 6 halfwords a voice: SSA, LSAX, NAX, the high half first
;; the common registers, 14h halfwords a core from 3B0h: MVOLL, MVOLR, EVOLL, EVOLR, AVOLL, AVOLR, BVOLL, BVOLR
(defconstant +r-mvol+ #x3B0)
(defconstant +r-irqa-hi+ #xCE)
(defconstant +r-irqa-lo+ #xCF)
(defconstant +r-tsa-hi+ #xD4)
(defconstant +r-tsa-lo+ #xD5)
(defconstant +r-std+ #xD6)
(defconstant +r-admas+ #xD8)
(defconstant +r-endx+ #x1A0)             ; voices 0-15, then 16-23
(defconstant +r-statx+ #x1A2)
(defconstant +r-irqinfo+ #x3E1)          ; 7C2h, common

(defmacro spu2-reg (s i) `(aref (spu2-regs ,s) ,i))

(defun spu2-statx (s core)
  (declare (type spu2 s) (type (unsigned-byte 32) core))
  (spu2-reg s (+ (* core #x200) +r-statx+)))

(defun set-statx (s core v)
  (declare (type spu2 s) (type (unsigned-byte 32) core v))
  (setf (spu2-reg s (+ (* core #x200) +r-statx+)) (logand v #xFFFF))
  nil)

(defun dma-mode (s core)
  "the core's transfer mode, ATTR bits 4-5"
  (declare (type spu2 s) (type (unsigned-byte 32) core))
  (ldb (byte 2 4) (spu2-reg s (+ (* core #x200) +r-attr+))))

(defun spu2-reset (s)
  "the SPU2 at the IOP's reset: registers 0 but STATX's DMA ready and MMIX, every voice off, no transfer, no AutoDMA"
  (declare (type spu2 s))
  (dotimes (i #x400) (setf (spu2-reg s i) 0))
  (spuv-reset (spu2-voices0 s))
  (spuv-reset (spu2-voices1 s))
  (setf (spu2-reg s +r-mmix+) #xFF0 (spu2-reg s (+ #x200 +r-mmix+)) #xFFC
        (spu2-mixl s) 0 (spu2-mixr s) 0 (spu2-wetl s) 0 (spu2-wetr s) 0 (spu2-inl s) 0 (spu2-inr s) 0
        (spu2-cap s) 0 (spu2-out-n s) 0)
  (dotimes (c 2)
    (set-statx s c #x80)
    (setf (aref (spu2-tsa s) c) 0 (aref (spu2-filled s) c) 0 (aref (spu2-play s) c) 0 (aref (spu2-left s) c) 0
          (aref (spu2-fill s) c) 0 (aref (spu2-src s) c) 0 (aref (spu2-pending s) c) 0))
  (setf (spu2-irq s) 0 (spu2-dma-ends s) 0)
  nil)

(defun irqa (s core)
  (declare (type spu2 s) (type (unsigned-byte 32) core))
  (let ((b (* core #x200)))
    (logand (logior (ash (spu2-reg s (+ b +r-irqa-hi+)) 16) (spu2-reg s (+ b +r-irqa-lo+))) #xFFFFF)))

(defun touch (s a)
  "a transfer reached halfword A: the interrupt of a core whose IRQA it is, enabled and not already flagged"
  (declare (type spu2 s) (type (unsigned-byte 32) a))
  (dotimes (c 2)
    (when (and (logbitp 6 (spu2-reg s (+ (* c #x200) +r-attr+))) (= (irqa s c) a)
               (not (logbitp (+ c 2) (spu2-reg s +r-irqinfo+))))
      (setf (spu2-reg s +r-irqinfo+) (logior (spu2-reg s +r-irqinfo+) (ash 4 c))
            (spu2-irq s) (logior (spu2-irq s) (ash 1 c)))))
  nil)

(defun put (s core h)
  "halfword H to the core's TSA, which steps"
  (declare (type spu2 s) (type (unsigned-byte 32) core h))
  (let ((a (aref (spu2-tsa s) core)))
    (setf (aref (spu2-ram s) a) (logand h #xFFFF))
    (touch s a)
    (setf (aref (spu2-tsa s) core) (logand (+ a 1) #xFFFFF)))
  nil)

;;; ---- the voices ---------------------------------------------------------------------------

(defun voice-block (s b v)
  "voice V of bank B reads the block at its address: its eight halfwords touched, then decoded"
  (declare (type spu2 s) (type spu-voices b) (type (unsigned-byte 8) v))
  (let ((a (aref (spuv-addr b) v)) (blk (spuv-block b)))
    (declare (type (unsigned-byte 32) a))
    (dotimes (k 8)
      (let ((h (aref (spu2-ram s) (+ a k))))
        (touch s (+ a k))
        (setf (aref blk (* 2 k)) (logand h #xFF) (aref blk (+ (* 2 k) 1)) (ash h -8))))
    (spuv-decode b v a))
  nil)

(defun voice-of (o)
  "the voice whose address registers hold core offset O (a halfword index, E0h-16Fh)"
  (declare (type (unsigned-byte 32) o))
  (floor (- o +r-voice-addr+) 6))

(defun voices-read (s core b o)
  "the register at halfword index O of CORE, whose voices are bank B"
  (declare (type spu2 s) (type (unsigned-byte 32) core o) (type spu-voices b))
  (let ((i (+ (* core #x200) o)))
    (declare (type (unsigned-byte 32) i))
    (cond ((< o #xC0)
           (let ((v (ash o -3)) (r (logand o 7)))
             (case r
               (5 (logand (aref (spuv-env b) v) #xFFFF))                                   ; ENVX
               (6 (logand (spu-volume-level (spu2-reg s (- i 6))) #xFFFF))                  ; VOLXL
               (7 (logand (spu-volume-level (spu2-reg s (- i 6))) #xFFFF))                  ; VOLXR
               (t (spu2-reg s i)))))
          ((and (>= o +r-voice-addr+) (< o (+ +r-voice-addr+ 144)))
           (let* ((v (voice-of o)) (r (- o +r-voice-addr+ (* 6 v)))
                  (nax (logand (+ (aref (spuv-addr b) v) 1
                                  (ash (min 27 (ash (aref (spuv-counter b) v) -12)) -2))
                               #xFFFFF)))
             (declare (type (unsigned-byte 32) v r nax))
             (case r
               (2 (ash (aref (spuv-repeat b) v) -16))                                        ; LSAX
               (3 (logand (aref (spuv-repeat b) v) #xFFFF))
               (4 (ash nax -16))                                                             ; NAX
               (5 (logand nax #xFFFF))
               (t (spu2-reg s i)))))
          ((= o +r-endx+) (logand (spuv-endx b) #xFFFF))
          ((= o (+ +r-endx+ 1)) (ash (spuv-endx b) -16))
          (t (spu2-reg s i)))))

(defun voices-write (s core b o h)
  "halfword H to the register at halfword index O of CORE, whose voices are bank B"
  (declare (type spu2 s) (type (unsigned-byte 32) core o h) (type spu-voices b))
  (let ((i (+ (* core #x200) o)))
    (declare (type (unsigned-byte 32) i))
    (cond ((or (= o +r-kon+) (= o (+ +r-kon+ 1)))
           (setf (spu2-reg s i) h)
           (let ((first (if (= o +r-kon+) 0 16)))
             (dotimes (k (if (= first 0) 16 8))
               (when (logbitp k h)
                 (let* ((v (+ first k)) (a (+ (* core #x200) +r-voice-addr+ (* 6 v))))
                   (spuv-key-on b v (logand (logior (ash (logand (spu2-reg s a) #xF) 16) (spu2-reg s (+ a 1))) #xFFFF8))
                   (voice-block s b v))))))
          ((or (= o +r-koff+) (= o (+ +r-koff+ 1)))
           (setf (spu2-reg s i) h)
           (let ((first (if (= o +r-koff+) 0 16)))
             (dotimes (k (if (= first 0) 16 8))
               (when (logbitp k h) (spuv-key-off b (+ first k))))))
          ((and (>= o +r-voice-addr+) (< o (+ +r-voice-addr+ 144)))
           (let* ((v (voice-of o)) (r (- o +r-voice-addr+ (* 6 v))) (old (aref (spuv-repeat b) v)))
             (declare (type (unsigned-byte 32) v r old))
             (case r
               (2 (setf (aref (spuv-repeat b) v) (logior (ash (logand h #xF) 16) (logand old #xFFFF))))
               (3 (setf (aref (spuv-repeat b) v) (logior (logand old #xF0000) (logand h #xFFF8))))
               ((4 5)
                (unless (logbitp 0 (spu2-said s))
                  (setf (spu2-said s) (logior (spu2-said s) 1))
                  (say 0 "spu2: a write of a voice's NAX is refused: the voice reads on where it was (said once)")))
               (t (setf (spu2-reg s i) h)))))
          ((= o +r-endx+) (setf (spuv-endx b) (logand (spuv-endx b) #xFF0000)))   ; written: that half's flags clear
          ((= o (+ +r-endx+ 1)) (setf (spuv-endx b) (logand (spuv-endx b) #xFFFF)))
          (t (setf (spu2-reg s i) h))))
  nil)

(defun capture (s a v)
  "sample V to the capture area's halfword A: a write there, at a core's IRQA its interrupt"
  (declare (type spu2 s) (type (unsigned-byte 32) a) (type (signed-byte 32) v))
  (touch s a)
  (setf (aref (spu2-ram s) a) (logand v #xFFFF))
  nil)

(defun core-voices (s core b)
  "a sample of CORE's 24 voices (bank B): their mixes, dry into MIXL and MIXR, wet into WETL and WETR; the outputs of
   voices 1 and 3 captured"
  (declare (type spu2 s) (type (unsigned-byte 32) core) (type spu-voices b))
  (let* ((base (* core #x200)) (attr (spu2-reg s (+ base +r-attr+)))
         (pmon (logior (spu2-reg s (+ base +r-pmon+)) (ash (spu2-reg s (+ base +r-pmon+ 1)) 16)))
         (non (logior (spu2-reg s (+ base +r-non+)) (ash (spu2-reg s (+ base +r-non+ 1)) 16)))
         (vmixl (logior (spu2-reg s (+ base +r-vmixl+)) (ash (spu2-reg s (+ base +r-vmixl+ 1)) 16)))
         (vmixr (logior (spu2-reg s (+ base +r-vmixr+)) (ash (spu2-reg s (+ base +r-vmixr+ 1)) 16)))
         (vmixel (logior (spu2-reg s (+ base +r-vmixel+)) (ash (spu2-reg s (+ base +r-vmixel+ 1)) 16)))
         (vmixer (logior (spu2-reg s (+ base +r-vmixer+)) (ash (spu2-reg s (+ base +r-vmixer+ 1)) 16)))
         (suml 0) (sumr 0) (wetl 0) (wetr 0))
    (declare (type (unsigned-byte 32) base attr pmon non vmixl vmixr vmixel vmixer)
             (type (signed-byte 32) suml sumr wetl wetr))
    (spuv-noise-step b (bit-field attr 10 4) (+ 4 (bit-field attr 8 2)))
    (dotimes (v 24)
      (let* ((r (+ base (* 8 v)))
             (step (spuv-step b v (spu2-reg s (+ r 2)) (if (and (> v 0) (logbitp v pmon)) 1 0)))
             (out (spuv-sample b v (bit-at non v)))
             (l (ash (* out (spu-volume-level (spu2-reg s r))) -15))
             (rt (ash (* out (spu-volume-level (spu2-reg s (+ r 1)))) -15)))
        (declare (type (unsigned-byte 32) r step) (type (signed-byte 32) out l rt))
        (when (logbitp v vmixl) (setq suml (+ suml l)))
        (when (logbitp v vmixr) (setq sumr (+ sumr rt)))
        (when (logbitp v vmixel) (setq wetl (+ wetl l)))
        (when (logbitp v vmixer) (setq wetr (+ wetr rt)))
        (when (= v 1) (capture s (+ (if (= core 0) #x400 #xC00) (spu2-cap s)) out))
        (when (= v 3) (capture s (+ (if (= core 0) #x600 #xE00) (spu2-cap s)) out))
        (spuv-envelope b v (spu2-reg s (+ r 3)) (spu2-reg s (+ r 4)))
        (when (= (spuv-advance b v step) 1)
          (spuv-next-address b v 8 #xFFFFF)
          (voice-block s b v))))
    (setf (spu2-mixl s) (clamp16 suml) (spu2-mixr s) (clamp16 sumr)
          (spu2-wetl s) (clamp16 wetl) (spu2-wetr s) (clamp16 wetr))
    (let ((a (+ (if (= core 0) #x1000 #x1800) (spu2-cap s))))
      (declare (type (unsigned-byte 32) a))
      (capture s a (spu2-mixl s))
      (capture s (+ a #x200) (spu2-mixr s))
      (capture s (+ a #x400) (spu2-wetl s))
      (capture s (+ a #x600) (spu2-wetr s))))
  nil)

(defun core-input (s core)
  "the sound data input of CORE this sample into INL and INR: AutoDMA's block playing, read where it plays, times
   BVOL; nothing when none plays"
  (declare (type spu2 s) (type (unsigned-byte 32) core))
  (let ((left (aref (spu2-left s) core)))
    (declare (type (unsigned-byte 32) left))
    (if (= left 0)
        (setf (spu2-inl s) 0 (spu2-inr s) 0)
        (let ((a (+ #x2000 (* core #x400) (* (aref (spu2-play s) core) #x100) (- 256 left)))
              (v (+ +r-mvol+ (* core #x14) 6)))
          (declare (type (unsigned-byte 32) a v))
          (touch s a)
          (touch s (+ a #x200))
          (setf (spu2-inl s) (ash (* (sext 16 (aref (spu2-ram s) a)) (sext 16 (spu2-reg s v))) -15)
                (spu2-inr s) (ash (* (sext 16 (aref (spu2-ram s) (+ a #x200))) (sext 16 (spu2-reg s (+ v 1)))) -15)))))
  nil)

(defun core-mix (s core ext right)
  "CORE's output this sample, left or RIGHT (1): its voices' dry mix, its sound data input and the external input
   EXT, each as MMIX lets it through, clamped, times the master volume"
  (declare (type spu2 s) (type (unsigned-byte 32) core right) (type (signed-byte 32) ext))
  (let ((mmix (spu2-reg s (+ (* core #x200) +r-mmix+))) (sum 0))
    (declare (type (unsigned-byte 32) mmix) (type (signed-byte 32) sum))
    (when (logbitp (- 11 right) mmix) (setq sum (+ sum (if (= right 1) (spu2-mixr s) (spu2-mixl s)))))
    (when (logbitp (- 7 right) mmix) (setq sum (+ sum (if (= right 1) (spu2-inr s) (spu2-inl s)))))
    (when (logbitp (- 3 right) mmix) (setq sum (+ sum ext)))
    (ash (* (clamp16 sum) (spu-volume-level (spu2-reg s (+ +r-mvol+ (* core #x14) right)))) -15)))

(defun spu2-sample (s)
  "a sample of both cores: core 0's output, captured, times AVOL is core 1's external input; core 1's is a frame of
   SPU2-OUT; then the capture areas' position a sample on"
  (declare (type spu2 s))
  (core-voices s 0 (spu2-voices0 s))
  (core-input s 0)
  (let ((l0 (core-mix s 0 0 0)) (r0 (core-mix s 0 0 1)))
    (declare (type (signed-byte 32) l0 r0))
    (capture s (+ #x800 (spu2-cap s)) l0)
    (capture s (+ #xA00 (spu2-cap s)) r0)
    (core-voices s 1 (spu2-voices1 s))
    (core-input s 1)
    (let ((l (clamp16 (core-mix s 1 (ash (* l0 (sext 16 (spu2-reg s (+ +r-mvol+ #x14 4)))) -15) 0)))
          (r (clamp16 (core-mix s 1 (ash (* r0 (sext 16 (spu2-reg s (+ +r-mvol+ #x14 5)))) -15) 1)))
          (n (spu2-out-n s)))
      (declare (type (signed-byte 32) l r) (type (unsigned-byte 32) n))
      (when (< n 256)
        (setf (aref (spu2-out s) (* 2 n)) l (aref (spu2-out s) (+ (* 2 n) 1)) r (spu2-out-n s) (+ n 1)))))
  (setf (spu2-cap s) (logand (+ (spu2-cap s) 1) #x1FF))
  nil)

(defun spu2-read16 (s off)
  "the register at byte offset OFF (even, 0-7FEh)"
  (declare (type spu2 s) (type (unsigned-byte 32) off))
  (let* ((i (ash (logand off #x7FE) -1)) (core (if (and (>= i #x200) (< i #x3B0)) 1 0)) (o (- i (* core #x200))))
    (declare (type (unsigned-byte 32) i core o))
    (cond ((>= i #x3B0) (spu2-reg s i))
          ((= o +r-tsa-hi+) (ash (aref (spu2-tsa s) core) -16))
          ((= o +r-tsa-lo+) (logand (aref (spu2-tsa s) core) #xFFFF))
          ((= core 0) (voices-read s 0 (spu2-voices0 s) o))
          (t (voices-read s 1 (spu2-voices1 s) o)))))

(defun attr-write (s core v)
  (declare (type spu2 s) (type (unsigned-byte 32) core v))
  (let* ((a (+ (* core #x200) +r-attr+)) (old (ldb (byte 2 4) (spu2-reg s a))) (new (ldb (byte 2 4) v))
         (st (spu2-statx s core)))
    (declare (type (unsigned-byte 32) a old new st))
    (setf (spu2-reg s a) (logand v #xFFFF))
    (unless (logbitp 6 v)
      (setf (spu2-reg s +r-irqinfo+) (logand (spu2-reg s +r-irqinfo+) (lognot (ash 4 core)) #xFFFF)))
    (cond ((and (= new 0) (not (logbitp 10 st))) (set-statx s core (logand st (lognot #x80))))
          ((and (= old 0) (/= new 0)) (set-statx s core (logior st #x80)))))
  nil)

(defun adma-on-p (s core)
  (declare (type spu2 s) (type (unsigned-byte 32) core))
  (logbitp core (spu2-reg s (+ (* core #x200) +r-admas+))))

(defun dma-end (s core)
  "a DMA of the core ended: STATX.10 clear, STATX.7 set when ATTR asks for DMA"
  (declare (type spu2 s) (type (unsigned-byte 32) core))
  (let ((st (logand (spu2-statx s core) (lognot #x400))))
    (set-statx s core (if (/= (dma-mode s core) 0) (logior st #x80) st)))
  nil)

(defun adma-stop (s core)
  "AutoDMA off: the halves free, nothing plays, a DMA waiting on them ends"
  (declare (type spu2 s) (type (unsigned-byte 32) core))
  (setf (aref (spu2-filled s) core) 0 (aref (spu2-left s) core) 0 (aref (spu2-fill s) core) 0)
  (unless (= (aref (spu2-pending s) core) 0)
    (setf (aref (spu2-pending s) core) 0 (spu2-dma-ends s) (logior (spu2-dma-ends s) (ash 1 core)))
    (dma-end s core))
  nil)

(defun spu2-write16 (s off v)
  "a write of V to the register at byte offset OFF (even, 0-7FEh)"
  (declare (type spu2 s) (type (unsigned-byte 32) off v))
  (let* ((i (ash (logand off #x7FE) -1)) (core (if (and (>= i #x200) (< i #x3B0)) 1 0)) (o (- i (* core #x200)))
         (h (logand v #xFFFF)))
    (declare (type (unsigned-byte 32) i core o h))
    (cond ((>= i #x3B0) (setf (spu2-reg s i) h))
          ((= o +r-attr+) (attr-write s core h))
          ((= o +r-tsa-hi+)
           (setf (aref (spu2-tsa s) core) (logior (ash (logand h #xF) 16) (logand (aref (spu2-tsa s) core) #xFFFF))))
          ((= o +r-tsa-lo+)
           (setf (aref (spu2-tsa s) core) (logior (logand (aref (spu2-tsa s) core) #xF0000) h)))
          ((= o +r-std+) (put s core h))
          ((= o +r-admas+)
           (setf (spu2-reg s i) h)
           (unless (logbitp core h) (adma-stop s core)))
          ((= o +r-statx+))                                               ; read-only here
          ((= core 0) (voices-write s 0 (spu2-voices0 s) o h))
          (t (voices-write s 1 (spu2-voices1 s) o h))))
  nil)

(defun adma-fill (s core)
  "blocks of the DMA waiting on the core's AutoDMA into its free halves; the DMA ends with its last halfword"
  (declare (type spu2 s) (type (unsigned-byte 32) core))
  (loop
    (let ((half (aref (spu2-fill s) core)) (n (aref (spu2-pending s) core)))
      (declare (type (unsigned-byte 32) half n))
      (when (or (= n 0) (logbitp half (aref (spu2-filled s) core))) (return))
      (let ((src (aref (spu2-src s) core)) (k (min n 512))
            (lbase (+ #x2000 (* core #x400) (* half #x100))))
        (declare (type (unsigned-byte 32) src k lbase))
        (dotimes (j k)
          (let ((a (if (< j 256) (+ lbase j) (+ lbase #x200 (- j 256)))))
            (setf (aref (spu2-ram s) a) (mem-read 16 (+ src (* 2 j)) :le))
            (touch s a)))
        (setf (aref (spu2-src s) core) (+ src (* 2 k)) (aref (spu2-pending s) core) (- n k)
              (aref (spu2-filled s) core) (logior (aref (spu2-filled s) core) (ash 1 half))
              (aref (spu2-fill s) core) (logxor half 1))
        ;; nothing playing: this half starts
        (when (= (aref (spu2-left s) core) 0)
          (setf (aref (spu2-play s) core) half (aref (spu2-left s) core) 256))
        (when (= (aref (spu2-pending s) core) 0)
          (setf (spu2-dma-ends s) (logior (spu2-dma-ends s) (ash 1 core)))
          (dma-end s core)))))
  nil)

(defun spu2-dma-start (s core write src n)
  "the core's DMA (channel 4 or 7) of N halfwords: WRITE 1 from the flat address SRC to the SPU2, 0 back to it
   -> 1 when it ended at once, 0 when it waits for AutoDMA's halves (SPU2-TAKE-DMA-ENDS says when it ends)"
  (declare (type spu2 s) (type (unsigned-byte 32) core write src n))
  (set-statx s core (logior (logand (spu2-statx s core) (lognot #x80)) #x400))
  (cond ((and (= write 1) (adma-on-p s core))
         (setf (aref (spu2-src s) core) src (aref (spu2-pending s) core) n)
         (adma-fill s core)
         (if (= (aref (spu2-pending s) core) 0)
             (progn (setf (spu2-dma-ends s) (logand (spu2-dma-ends s) (lognot (ash 1 core)))) 1)
             0))
        ((= write 1)
         (dotimes (j n) (put s core (mem-read 16 (+ src (* 2 j)) :le)))
         (dma-end s core)
         1)
        (t
         (dotimes (j n)
           (let ((a (aref (spu2-tsa s) core)))
             (mem-write 16 (+ src (* 2 j)) (aref (spu2-ram s) a) :le)
             (touch s a)
             (setf (aref (spu2-tsa s) core) (logand (+ a 1) #xFFFFF))))
         (dma-end s core)
         1)))

(defun adma-sample (s c)
  "a sample of core C's AutoDMA: the half playing a sample on; played, it frees, the other plays if it holds a
   block, and a waiting DMA fills what is free"
  (declare (type spu2 s) (type (unsigned-byte 32) c))
  (when (> (aref (spu2-left s) c) 0)
    (setf (aref (spu2-left s) c) (- (aref (spu2-left s) c) 1))
    (when (= (aref (spu2-left s) c) 0)
      (let ((h (aref (spu2-play s) c)))
        (setf (aref (spu2-filled s) c) (logand (aref (spu2-filled s) c) (lognot (ash 1 h))))
        (when (logbitp (logxor h 1) (aref (spu2-filled s) c))
          (setf (aref (spu2-play s) c) (logxor h 1) (aref (spu2-left s) c) 256)))
      (adma-fill s c)))
  nil)

(defun spu2-advance (s samples)
  "SAMPLES of the SPU2's time (48 kHz), each: the voices and the mix, a frame of SPU2-OUT, then AutoDMA's halves"
  (declare (type spu2 s) (type (unsigned-byte 32) samples))
  (dotimes (k samples)
    (spu2-sample s)
    (dotimes (c 2) (adma-sample s c)))
  nil)

(defun spu2-to-event (s)
  "the samples until the machine must bring the SPU2 up to its clock, or +SPU2-NEVER+: 1 while a core's interrupt is
   enabled (a voice may meet IRQA at any sample); the room of SPU2-OUT while a voice is on or sound data plays;
   the samples until a waiting DMA can go on (a half frees)"
  (declare (type spu2 s))
  (let ((w +spu2-never+))
    (declare (type (unsigned-byte 32) w))
    (dotimes (c 2)
      (when (> (aref (spu2-left s) c) 0)
        (setq w (min w (max 1 (- 256 (spu2-out-n s)))))
        (when (> (aref (spu2-pending s) c) 0) (setq w (min w (aref (spu2-left s) c))))))
    (dotimes (v 24)
      (unless (and (= (aref (spuv-phase (spu2-voices0 s)) v) 0) (= (aref (spuv-phase (spu2-voices1 s)) v) 0))
        (setq w (min w (max 1 (- 256 (spu2-out-n s)))))))
    (when (or (logbitp 6 (spu2-reg s +r-attr+)) (logbitp 6 (spu2-reg s (+ #x200 +r-attr+)))) (setq w 1))
    w))

(defun spu2-take-irq (s)
  "the cores whose interrupt came since the last call, a bit each"
  (declare (type spu2 s))
  (let ((v (spu2-irq s))) (setf (spu2-irq s) 0) v))

(defun spu2-take-dma-ends (s)
  "the cores whose waiting DMA ended since the last call, a bit each"
  (declare (type spu2 s))
  (let ((v (spu2-dma-ends s))) (setf (spu2-dma-ends s) 0) v))
