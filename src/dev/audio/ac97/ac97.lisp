;;;; ac97.lisp - Intel ICH AC'97 Audio Controller (NAM mixer + NABM 32-entry BDL bus master).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Intel Audio Codec '97 Revision 2.3 Specification ([AC97-23]), Section 5
;;;; (Mixer Register Map), and Intel 82801AA/82801AB/82801BA I/O Controller Hub
;;;; (ICH/ICH2) Programmer's Reference Manual ([INTEL-ICH]), Section 12
;;;; (AC'97 Digital Controller: NAM BAR0 and NABM BAR1).
;;;;
;;;; Two declarative register banks over one AC97 state struct:
;;;;   - AC97-NAM  (BAR0, 256 bytes, 16-bit registers at even offsets 00h..7Eh)
;;;;   - AC97-NABM (BAR1, 64 bytes, 32-bit words with byte-lane :parts for 8/16/32b
;;;;     accesses across PCM In 00h, PCM Out 10h, Mic In 20h, GLOB_CNT 2Ch,
;;;;     GLOB_STA 30h, CAS 34h)
;;;;
;;;; Each NABM channel walks a 32-entry Buffer Descriptor List (BDL) at BDBAR:
;;;;   dword 0: 32-bit buffer physical address (even-aligned)
;;;;   dword 1: bits 15:0 sample count (16-bit samples), bit 30 BUP, bit 31 IOC.
;;;; AC97-STEP renders stereo 16-bit PCM frames with Master + PCM Out attenuation
;;;; and mute control, updates CIV/PIV/PICB/SR, and updates GLOB_STA and DEV-IRQ.
;;;;
;;;; Not described yet: 4/6-channel PCM out (20-bit/surround/LFE), S/PDIF output,
;;;; modem codec registers, and live microphone capture input (ADC/Mic produce 0).

(in-package :dev.audio.ac97)

(defconstant +ac97-ch-pi+ 0)              ; PCM In  (00h..0Fh)
(defconstant +ac97-ch-po+ 1)              ; PCM Out (10h..1Fh)
(defconstant +ac97-ch-mc+ 2)              ; Mic In  (20h..2Fh)

;; NABM SR bits (bits 16..20 of word +04h, i.e., bits 0..4 of 16-bit SR)
(defconstant +sr-dch+   #x0001)           ; DMA Controller Halted
(defconstant +sr-celv+  #x0002)           ; Current Equals Last Valid
(defconstant +sr-lvbci+ #x0004)           ; Last Valid Buffer Completion Interrupt
(defconstant +sr-bcis+  #x0008)           ; Buffer Completion Interrupt Status
(defconstant +sr-fifoe+ #x0010)           ; FIFO Error

;; NABM CR bits (bits 24..28 of word +08h, i.e., bits 0..4 of 8-bit CR)
(defconstant +cr-rpbm+  #x01)             ; Run/Pause Bus Master
(defconstant +cr-rr+    #x02)             ; Reset Registers
(defconstant +cr-lvbie+ #x04)             ; Last Valid Buffer Interrupt Enable
(defconstant +cr-feie+  #x08)             ; FIFO Error Interrupt Enable
(defconstant +cr-ioce+  #x10)             ; Interrupt On Completion Enable

;; Compile-time 64-entry Q15 attenuation table: 1.5 dB per step ([AC97-23] Table 25)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun ac97-vol-q15-table ()
    (loop for i below 64 collect (round (* 32767.0d0 (expt 10.0d0 (/ (* -1.5d0 i) 20.0d0)))))))

(declaim (type (simple-array u16 (64)) *ac97-atten-q15*))
(defparameter *ac97-atten-q15*
  (make-array 64 :element-type 'u16 :initial-contents '#.(ac97-vol-q15-table)))

(defstruct (ac97 (:include dev))
  ;; NAM 16-bit mixer registers (64 words = 128 bytes, 00h..7Eh)
  (nam (make-array 64 :element-type 'u16 :initial-element 0) :type (simple-array u16 (64)))
  ;; NABM 3 channels (0=PI, 1=PO, 2=MC)
  (bdbar (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  (civ-lvi-sr (make-array 3 :element-type 'u32 :initial-element #x00010000) :type (simple-array u32 (3)))
  (picb-piv-cr (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  ;; Per-channel active BDL descriptor tracking
  (buf-pa (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  (buf-pos (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  (buf-flags (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  (buf-loaded (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  ;; Global NABM registers
  (glob-cnt 0 :type u32)
  (glob-sta #x00000100 :type u32)         ; PCR (bit 8) = Primary Codec Ready
  (cas 0 :type u32)
  ;; Output tracking
  (last-l 0 :type s32)
  (last-r 0 :type s32)
  (frames-played 0 :type u64))

;;; ---- Machine / test hooks -------------------------------------------------------------------

(declaim (notinline ac97-dma-read8 ac97-dma-write8 ac97-sample-out))

(defun ac97-dma-read8 (a pa)
  (declare (type ac97 a) (type u64 pa) (ignore a))
  (dev-dma-read8 pa))

(defun ac97-dma-write8 (a pa v)
  (declare (type ac97 a) (type u64 pa) (type u32 v) (ignore a))
  (dev-dma-write8 pa (logand v #xFF))
  nil)

(defun ac97-sample-out (a l r)
  "Called for each rendered 16-bit signed stereo PCM frame (L, R)."
  (declare (type ac97 a) (type s32 l r) (ignore a l r))
  nil)

(defun dma-rd16 (a pa)
  (declare (type ac97 a) (type u64 pa))
  (logior (ac97-dma-read8 a pa) (ash (ac97-dma-read8 a (+ pa 1)) 8)))

(defun dma-rd32 (a pa)
  (declare (type ac97 a) (type u64 pa))
  (logior (dma-rd16 a pa) (ash (dma-rd16 a (+ pa 2)) 16)))

(defun dma-wr16 (a pa v)
  (declare (type ac97 a) (type u64 pa) (type u32 v))
  (ac97-dma-write8 a pa (logand v #xFF))
  (ac97-dma-write8 a (+ pa 1) (logand (ash v -8) #xFF))
  nil)

;;; ---- Channel accessors & Interrupts ---------------------------------------------------------

(defun ch-civ (a ch) (declare (type ac97 a) (type u32 ch)) (logand (aref (ac97-civ-lvi-sr a) ch) #x1F))
(defun ch-lvi (a ch) (declare (type ac97 a) (type u32 ch)) (ldb (byte 5 8) (aref (ac97-civ-lvi-sr a) ch)))
(defun ch-sr  (a ch) (declare (type ac97 a) (type u32 ch)) (ldb (byte 16 16) (aref (ac97-civ-lvi-sr a) ch)))
(defun ch-picb (a ch) (declare (type ac97 a) (type u32 ch)) (logand (aref (ac97-picb-piv-cr a) ch) #xFFFF))
(defun ch-cr  (a ch) (declare (type ac97 a) (type u32 ch)) (ldb (byte 8 24) (aref (ac97-picb-piv-cr a) ch)))

(defun ch-set-civ (a ch v)
  (declare (type ac97 a) (type u32 ch v))
  (setf (aref (ac97-civ-lvi-sr a) ch) (dpb (logand v #x1F) (byte 8 0) (aref (ac97-civ-lvi-sr a) ch))
        (aref (ac97-picb-piv-cr a) ch) (dpb (logand (+ v 1) #x1F) (byte 8 16) (aref (ac97-picb-piv-cr a) ch)))
  nil)

(defun ch-set-sr (a ch sr)
  (declare (type ac97 a) (type u32 ch sr))
  (setf (aref (ac97-civ-lvi-sr a) ch) (dpb (logand sr #xFFFF) (byte 16 16) (aref (ac97-civ-lvi-sr a) ch)))
  nil)

(defun ch-set-picb (a ch picb)
  (declare (type ac97 a) (type u32 ch picb))
  (setf (aref (ac97-picb-piv-cr a) ch) (dpb (logand picb #xFFFF) (byte 16 0) (aref (ac97-picb-piv-cr a) ch)))
  nil)

(defun ch-irq-active-p (a ch)
  (declare (type ac97 a) (type u32 ch))
  (let ((sr (ch-sr a ch)) (cr (ch-cr a ch)))
    (declare (type u32 sr cr))
    (or (and (logbitp 2 sr) (logbitp 2 cr))
        (and (logbitp 3 sr) (logbitp 4 cr))
        (and (logbitp 4 sr) (logbitp 3 cr)))))

(defun ac97-irq-update (a)
  "Recompute GLOB_STA channel interrupt bits (PIINT=5, POINT=6, MINT=7) and DEV-IRQ."
  (declare (type ac97 a))
  (let* ((pi-i (if (ch-irq-active-p a +ac97-ch-pi+) #x20 0))
         (po-i (if (ch-irq-active-p a +ac97-ch-po+) #x40 0))
         (mc-i (if (ch-irq-active-p a +ac97-ch-mc+) #x80 0))
         (gs (logior (logand (ac97-glob-sta a) #xFFFFFF1F) pi-i po-i mc-i #x100)))
    (declare (type u32 pi-i po-i mc-i gs))
    (setf (ac97-glob-sta a) gs
          (dev-irq a) (if (/= (logior pi-i po-i mc-i) 0) 1 0)))
  nil)

(defun ac97-line (a)
  (declare (type ac97 a))
  (dev-irq a))

;;; ---- Mixer defaults & volume scaling ([AC97-23] 5.7) ----------------------------------------

(defun ac97-mixer-reset (a)
  "Reset AC'97 2.3 NAM mixer registers to specification defaults ([AC97-23] Table 22)."
  (declare (type ac97 a))
  (let ((m (ac97-nam a)))
    (declare (type (simple-array u16 (64)) m))
    (dotimes (i 64) (setf (aref m i) 0))
    (setf (aref m #x00) #x6A90            ; Reset / capabilities (18-bit ADC/DAC, 3D)
          (aref m #x01) #x8000            ; 02h Master Volume (muted)
          (aref m #x02) #x8000            ; 04h Aux Out / Headphone Volume
          (aref m #x03) #x8000            ; 06h Master Volume Mono
          (aref m #x04) #x0F0F            ; 08h Master Tone
          (aref m #x05) #x0000            ; 0Ah PC Beep Volume
          (aref m #x06) #x8008            ; 0Ch Phone Volume
          (aref m #x07) #x8008            ; 0Eh Mic Volume
          (aref m #x08) #x8808            ; 10h Line In Volume
          (aref m #x09) #x8808            ; 12h CD Volume
          (aref m #x0A) #x8808            ; 14h Video Volume
          (aref m #x0B) #x8808            ; 16h Aux In Volume
          (aref m #x0C) #x8808            ; 18h PCM Out Volume (muted, 0 dB = 08h)
          (aref m #x0D) #x0000            ; 1Ah Record Select
          (aref m #x0E) #x8000            ; 1Ch Record Gain
          (aref m #x0F) #x8000            ; 1Eh Record Gain Mic
          (aref m #x13) #x000F            ; 26h Powerdown Ctrl/Stat: REF/ANL/DAC/ADC ready
          (aref m #x14) #x0001            ; 28h Extended Audio ID: VRA supported
          (aref m #x15) #x0000            ; 2Ah Extended Audio Status/Control (VRA off)
          (aref m #x16) 48000             ; 2Ch PCM Front DAC Rate (48 kHz)
          (aref m #x17) 48000             ; 2Eh PCM Surround DAC Rate
          (aref m #x18) 48000             ; 30h PCM LFE DAC Rate
          (aref m #x19) 48000             ; 32h PCM LR ADC Rate
          (aref m #x1A) 48000             ; 34h PCM Mic ADC Rate
          (aref m #x3E) #x8384            ; 7Ch Vendor ID1 (SigmaTel)
          (aref m #x3F) #x7600))          ; 7Eh Vendor ID2
  nil)

(defun ac97-scale-sample (sample master pcm left-p)
  "Apply Master (02h) and PCM Out (18h) mute + 1.5 dB/step attenuation to signed 16-bit SAMPLE."
  (declare (type s32 sample) (type u32 master pcm))
  (when (or (logbitp 15 master) (logbitp 15 pcm))
    (return-from ac97-scale-sample 0))
  (let* ((m-step (if left-p (ldb (byte 6 8) master) (logand master #x3F)))
         ;; PCM Out gain: 08h = 0 dB, 00h = +12 dB, 1Fh = -34.5 dB; clamp boost to 0 dB step
         (p-raw (if left-p (ldb (byte 5 8) pcm) (logand pcm #x1F)))
         (p-step (if (> p-raw 8) (- p-raw 8) 0))
         (total (min 63 (+ m-step p-step)))
         (gain (aref *ac97-atten-q15* total)))
    (declare (type u32 m-step p-raw p-step total gain))
    (aud-sat16 (aud-q15 sample gain))))

;;; ---- Channel Reset & BDL Engine ([INTEL-ICH] 12.2) ------------------------------------------

(defun ac97-ch-reset (a ch)
  "Reset NABM bus-master channel CH (CR.RR)."
  (declare (type ac97 a) (type u32 ch))
  (setf (aref (ac97-civ-lvi-sr a) ch) #x00010000 ; CIV=0, LVI=0, SR=DCH
        (aref (ac97-picb-piv-cr a) ch) 0
        (aref (ac97-buf-pa a) ch) 0
        (aref (ac97-buf-pos a) ch) 0
        (aref (ac97-buf-flags a) ch) 0
        (aref (ac97-buf-loaded a) ch) 0)
  (ac97-irq-update a))

(defun ac97-fetch-bdl (a ch)
  "Fetch BDL entry at BDBAR + 8 * CIV for channel CH."
  (declare (type ac97 a) (type u32 ch))
  (let* ((civ (ch-civ a ch))
         (epa (+ (logand (aref (ac97-bdbar a) ch) #xFFFFFFF8) (* 8 civ)))
         (bpa (logand (dma-rd32 a epa) #xFFFFFFFE))
         (ctl (dma-rd32 a (+ epa 4)))
         (len (logand ctl #xFFFF)))
    (declare (type u32 civ bpa ctl len) (type u64 epa))
    (setf (aref (ac97-buf-pa a) ch) bpa
          (aref (ac97-buf-pos a) ch) 0
          (aref (ac97-buf-flags a) ch) ctl
          (aref (ac97-buf-loaded a) ch) 1)
    (ch-set-picb a ch len)
    (ch-set-civ a ch civ))
  nil)

(defun ac97-cr-write (a ch)
  "React to channel CH CR write (RR reset, RPBM start/pause)."
  (declare (type ac97 a) (type u32 ch))
  (let ((cr (ch-cr a ch)))
    (declare (type u32 cr))
    (when (logbitp 1 cr)                  ; RR: Reset Registers (self-clearing)
      (ac97-ch-reset a ch)
      (return-from ac97-cr-write nil))
    (if (logbitp 0 cr)                    ; RPBM=1: Run
        (progn
          (ch-set-sr a ch (logand (ch-sr a ch) (lognot (logior +sr-dch+ +sr-celv+))))
          (when (= (aref (ac97-buf-loaded a) ch) 0) (ac97-fetch-bdl a ch)))
        ;; RPBM=0: Pause -> set DCH
        (ch-set-sr a ch (logior (ch-sr a ch) +sr-dch+)))
    (ac97-irq-update a))
  nil)

(defun ac97-step-channel (a ch frames)
  "Advance NABM DMA channel CH by FRAMES stereo 16-bit frames (2 samples per frame)."
  (declare (type ac97 a) (type u32 ch frames))
  (when (or (not (logbitp 0 (ch-cr a ch))) (logbitp 0 (ch-sr a ch)))
    (return-from ac97-step-channel nil))
  (when (= (aref (ac97-buf-loaded a) ch) 0) (ac97-fetch-bdl a ch))
  (let ((master (aref (ac97-nam a) #x01))
        (pcm (aref (ac97-nam a) #x0C)))
    (declare (type u32 master pcm))
    (dotimes (f frames)
      (declare (ignore f))
      (when (logbitp 0 (ch-sr a ch)) (return))
      (let ((picb (ch-picb a ch)))
        (declare (type u32 picb))
        (when (>= picb 2)
          (let ((pa (+ (aref (ac97-buf-pa a) ch) (* 2 (aref (ac97-buf-pos a) ch)))))
            (declare (type u64 pa))
            (if (= ch +ac97-ch-po+)
                (let* ((rl (sext 16 (dma-rd16 a pa)))
                       (rr (sext 16 (dma-rd16 a (+ pa 2))))
                       (ol (ac97-scale-sample rl master pcm t))
                       (or-s (ac97-scale-sample rr master pcm nil)))
                  (declare (type s32 rl rr ol or-s))
                  (setf (ac97-last-l a) ol (ac97-last-r a) or-s
                        (ac97-frames-played a) (+ (ac97-frames-played a) 1))
                  (ac97-sample-out a ol or-s))
                (progn
                  (dma-wr16 a pa 0)
                  (dma-wr16 a (+ pa 2) 0))))
          (setf (aref (ac97-buf-pos a) ch) (+ (aref (ac97-buf-pos a) ch) 2))
          (setq picb (- picb 2))
          (ch-set-picb a ch picb))
        ;; Buffer exhausted (PICB < 2): complete entry and advance CIV
        (when (< picb 2)
          (let ((sr (ch-sr a ch))
                (flags (aref (ac97-buf-flags a) ch))
                (civ (ch-civ a ch))
                (lvi (ch-lvi a ch)))
            (declare (type u32 sr flags civ lvi))
            (when (logbitp 31 flags) (setq sr (logior sr +sr-bcis+))) ; IOC
            (if (= civ lvi)
                (progn
                  (setq sr (logior sr +sr-dch+ +sr-celv+ +sr-lvbci+))
                  (setf (aref (ac97-buf-loaded a) ch) 0)
                  (ch-set-sr a ch sr))
                (progn
                  (ch-set-civ a ch (logand (+ civ 1) #x1F))
                  (ch-set-sr a ch sr)
                  (ac97-fetch-bdl a ch)))
            (ac97-irq-update a))))))
  nil)

(defun ac97-step (a frames)
  "Advance active AC'97 PCM Out, PCM In, and Mic In channels by FRAMES stereo frames."
  (declare (type ac97 a) (type u32 frames))
  (ac97-step-channel a +ac97-ch-po+ frames)
  (ac97-step-channel a +ac97-ch-pi+ frames)
  (ac97-step-channel a +ac97-ch-mc+ frames)
  nil)

;;; ---- Declarative NAM Register Bank (BAR0, 256 bytes, 16-bit) --------------------------------

(defdevice ac97-nam :size #x100 :width 16 :order :le :lanes t :state (ac97 a :declared t)
  :rest 0)

(defdevreg ac97-nam reset-reg #x00 :place (aref (ac97-nam a) #x00) :access :ro :reset #x6A90
  :write ((ac97-mixer-reset a)))
(defdevreg ac97-nam master-vol  #x02 :place (aref (ac97-nam a) #x01) :reset #x8000 :keep #xBF3F)
(defdevreg ac97-nam aux-out-vol #x04 :place (aref (ac97-nam a) #x02) :reset #x8000 :keep #xBF3F)
(defdevreg ac97-nam mono-vol    #x06 :place (aref (ac97-nam a) #x03) :reset #x8000 :keep #x803F)
(defdevreg ac97-nam tone        #x08 :place (aref (ac97-nam a) #x04) :reset #x0F0F :keep #x0F0F)
(defdevreg ac97-nam pc-beep     #x0A :place (aref (ac97-nam a) #x05) :reset #x0000 :keep #x801E)
(defdevreg ac97-nam phone-vol   #x0C :place (aref (ac97-nam a) #x06) :reset #x8008 :keep #x801F)
(defdevreg ac97-nam mic-vol     #x0E :place (aref (ac97-nam a) #x07) :reset #x8008 :keep #x805F)
(defdevreg ac97-nam line-in-vol #x10 :place (aref (ac97-nam a) #x08) :reset #x8808 :keep #x9F1F)
(defdevreg ac97-nam cd-vol      #x12 :place (aref (ac97-nam a) #x09) :reset #x8808 :keep #x9F1F)
(defdevreg ac97-nam video-vol   #x14 :place (aref (ac97-nam a) #x0A) :reset #x8808 :keep #x9F1F)
(defdevreg ac97-nam aux-in-vol  #x16 :place (aref (ac97-nam a) #x0B) :reset #x8808 :keep #x9F1F)
(defdevreg ac97-nam pcm-out-vol #x18 :place (aref (ac97-nam a) #x0C) :reset #x8808 :keep #x9F1F)
(defdevreg ac97-nam rec-sel     #x1A :place (aref (ac97-nam a) #x0D) :reset #x0000 :keep #x0707)
(defdevreg ac97-nam rec-gain    #x1C :place (aref (ac97-nam a) #x0E) :reset #x8000 :keep #x8F0F)
(defdevreg ac97-nam rec-mic     #x1E :place (aref (ac97-nam a) #x0F) :reset #x8000 :keep #x800F)
(defdevreg ac97-nam gp-ctrl     #x20 :place (aref (ac97-nam a) #x10) :reset #x0000)
(defdevreg ac97-nam ctrl-3d     #x22 :place (aref (ac97-nam a) #x11) :reset #x0000)
(defdevreg ac97-nam powerdown   #x26 :place (aref (ac97-nam a) #x13) :reset #x000F
  :fields ((ready 0 4 :ro) (rsv 4 4 :ro) (pr 8 8)))
(defdevreg ac97-nam ext-id      #x28 :place (aref (ac97-nam a) #x14) :access :ro :reset #x0001)
(defdevreg ac97-nam ext-ctrl    #x2A :place (aref (ac97-nam a) #x15) :keep #x0001
  :write ((when (= (logand (aref (ac97-nam a) #x15) 1) 0)
            (dotimes (k 5) (setf (aref (ac97-nam a) (+ #x16 k)) 48000)))))
(defdevreg ac97-nam sample-rate (#x2C :count 5 :stride 2) :place (aref (ac97-nam a) (+ #x16 i)) :access :ro
  :write ((when (logbitp 0 (aref (ac97-nam a) #x15)) ; writable when VRA=1
            (setf (aref (ac97-nam a) (+ #x16 i)) (max 8000 (min 48000 v))))))
(defdevreg ac97-nam vendor-id1  #x7C :place (aref (ac97-nam a) #x3E) :access :ro :reset #x8384)
(defdevreg ac97-nam vendor-id2  #x7E :place (aref (ac97-nam a) #x3F) :access :ro :reset #x7600)

(define-device-access ac97-nam :read ac97-nam-reg-read :write ac97-nam-reg-write
  :parts (ac97-nam-reg-read-part ac97-nam-reg-write-part))

;; [INTEL-ICH] 12.2.10: hardware clears CAS to 0 when a codec (NAM) register access completes
(defun ac97-nam-read (a off)
  (declare (type ac97 a) (type u32 off))
  (let ((v (ac97-nam-reg-read a off)))
    (declare (type u16 v))
    (setf (ac97-cas a) 0)
    v))

(defun ac97-nam-write (a off word mask)
  (declare (type ac97 a) (type u32 off) (type u16 word mask))
  (ac97-nam-reg-write a off word mask)
  (setf (ac97-cas a) 0)
  nil)

(defun ac97-nam-read-part (a off bytes)
  (declare (type ac97 a) (type u32 off) (type (integer 1 4) bytes))
  (let ((v (ac97-nam-reg-read-part a off bytes)))
    (declare (type u32 v))
    (setf (ac97-cas a) 0)
    v))

(defun ac97-nam-write-part (a off bytes v)
  (declare (type ac97 a) (type u32 off v) (type (integer 1 4) bytes))
  (ac97-nam-reg-write-part a off bytes v)
  (setf (ac97-cas a) 0)
  nil)

;;; ---- Declarative NABM Register Bank (BAR1, 64 bytes, 32-bit) --------------------------------

(defdevice ac97-nabm :size #x40 :width 32 :order :le :lanes t :state (ac97 a :declared t)
  :rest 0)

(defdevreg ac97-nabm bdbar (#x00 :count 3 :stride #x10) :place (aref (ac97-bdbar a) i) :keep #xFFFFFFF8)
(defdevreg ac97-nabm civ-lvi-sr (#x04 :count 3 :stride #x10) :place (aref (ac97-civ-lvi-sr a) i)
  :fields ((civ 0 8 :ro) (lvi 8 5) (lvi-rsv 13 3 :ro)
           (dch 16 1 :ro) (celv 17 1 :ro) (lvbci 18 1 :w1c) (bcis 19 1 :w1c) (fifoe 20 1 :w1c) (sr-rsv 21 11 :ro))
  :write ((when (/= (logand mask #xFF00) 0) ; LVI written: if halted at completed LVI (CELV), advance CIV to next entry
            (let ((sr (ch-sr a i)) (civ (ch-civ a i)) (lvi (ch-lvi a i)))
              (declare (type u32 sr civ lvi))
              (when (/= civ lvi)
                (when (logbitp 1 sr)
                  (ch-set-civ a i (logand (+ civ 1) #x1F))
                  (setq sr (logand sr (lognot +sr-celv+))))
                (when (logbitp 0 (ch-cr a i))
                  (setq sr (logand sr (lognot (logior +sr-dch+ +sr-celv+)))))
                (ch-set-sr a i sr))))
          (ac97-irq-update a)))
(defdevreg ac97-nabm picb-piv-cr (#x08 :count 3 :stride #x10) :place (aref (ac97-picb-piv-cr a) i)
  :fields ((picb 0 16 :ro) (piv 16 8 :ro) (cr 24 5) (cr-rsv 29 3 :ro))
  :write ((when (/= (logand mask #xFF000000) 0) (ac97-cr-write a i))))

(defdevreg ac97-nabm glob-cnt #x2C :place (ac97-glob-cnt a)
  :write ((when (logbitp 1 written)       ; Cold reset (bit 1 = 0 holds reset, 1 releases)
            nil)
          (when (logbitp 2 written)       ; Warm reset (self-clearing)
            (setf (ac97-glob-cnt a) (logand (ac97-glob-cnt a) (lognot 4))))))
(defdevreg ac97-nabm glob-sta #x30 :place (ac97-glob-sta a) :reset #x00000100
  :fields ((gsci 0 1 :w1c) (miint 1 1 :ro) (moint 2 1 :ro) (rsv0 3 2 :ro)
           (piint 5 1 :ro) (point 6 1 :ro) (mint 7 1 :ro) (pcr 8 1 :ro) (scr 9 23 :ro))
  :write ((ac97-irq-update a)))
(defdevreg ac97-nabm cas #x34 :place (ac97-cas a) :access :ro :read-acts t
  :read (let ((v (ac97-cas a))) (declare (type u32 v)) (setf (ac97-cas a) 1) v)
  :write ((setf (ac97-cas a) 0)))

(define-device-access ac97-nabm :read ac97-nabm-read :write ac97-nabm-write
  :parts (ac97-nabm-read-part ac97-nabm-write-part))

(defun ac97-reset (a)
  "Full power-on reset of the Intel ICH AC'97 controller and codec mixer."
  (declare (type ac97 a))
  (dev-reset a)
  (ac97-mixer-reset a)
  (dotimes (ch 3)
    (setf (aref (ac97-bdbar a) ch) 0)
    (ac97-ch-reset a ch))
  (setf (ac97-glob-cnt a) 0 (ac97-glob-sta a) #x00000100 (ac97-cas a) 0
        (ac97-last-l a) 0 (ac97-last-r a) 0 (ac97-frames-played a) 0)
  (ac97-irq-update a))
