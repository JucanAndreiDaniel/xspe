;;;; hda.lisp - Intel High Definition Audio (HDA) controller and basic output/input codec.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Intel High Definition Audio Specification, Revision 1.0a (June 17, 2010)
;;;; ([INTEL-HDA]), Section 3.3 (High Definition Audio Controller Register Set),
;;;; Section 4.4 (CORB/RIRB), Section 4.5 (Buffer Descriptor List), and
;;;; Section 7.3 (Codec Verb and Parameter Controls).
;;;;
;;;; Controller configuration:
;;;;   - 4 Input Streams (streams 0..3 at 80h..E0h) and 4 Output Streams
;;;;     (streams 4..7 at 100h..160h), 64-bit DMA capable (GCAP = 4401h).
;;;;   - 256-entry CORB and RIRB rings (CORBSIZE/RIRBSIZE = 42h) plus ICOI/ICII/
;;;;     ICIS immediate command interface.
;;;;   - Built-in HDA Codec at address CAD 0:
;;;;       NID 0: Root (Vendor ID 8086:2800h, Rev 1.0, 1 subordinate AFG at NID 1)
;;;;       NID 1: Audio Function Group (4 widgets at NID 2..5)
;;;;       NID 2: Audio Output Converter (DAC)
;;;;       NID 3: Line Out Pin Complex (Jack Detect present)
;;;;       NID 4: Audio Input Converter (ADC)
;;;;       NID 5: Line In Pin Complex (Jack Detect present)
;;;;
;;;; Not described yet: unsolicited codec responses, stripe/bidirectional
;;;; streams, non-PCM formats (AC3/float), 20/24/32-bit sample unpacking beyond
;;;; 16-bit PCM, and live microphone capture input.

(in-package :dev.audio.hda)

(defconstant +hda-streams+ 8)             ; 0..3 input, 4..7 output
(defconstant +hda-out-first+ 4)
(defconstant +hda-max-verbs+ 256)

;; SDnCTL / SDnSTS bit masks (combined 32-bit word at +00h)
(defconstant +sd-ctl-srst+    #x00000001)
(defconstant +sd-ctl-run+     #x00000002)
(defconstant +sd-ctl-ioce+    #x00000004)
(defconstant +sd-ctl-feie+    #x00000008)
(defconstant +sd-ctl-deie+    #x00000010)
(defconstant +sd-sts-bcis+    #x04000000) ; bit 2 of SDnSTS (byte 3)
(defconstant +sd-sts-fifoe+   #x08000000) ; bit 3 of SDnSTS
(defconstant +sd-sts-dese+    #x10000000) ; bit 4 of SDnSTS
(defconstant +sd-sts-fifordy+ #x20000000) ; bit 5 of SDnSTS

(defstruct (hda (:include dev))
  ;; Global registers
  (gctl 0 :type u32)
  (wakeen-statests 0 :type u32)           ; low16=WAKEEN, high16=STATESTS
  (gsts 0 :type u32)
  (intctl 0 :type u32)
  (walclk 0 :type u32)
  (ssync 0 :type u32)
  ;; CORB
  (corblbase 0 :type u32)
  (corbubase 0 :type u32)
  (corbwp-rp 0 :type u32)                 ; low16=CORBWP, high16=CORBRP
  (corbctl-sts-sz #x00420000 :type u32)   ; byte0=CTL, byte1=STS, byte2=SIZE (42h=256)
  ;; RIRB
  (rirblbase 0 :type u32)
  (rirbubase 0 :type u32)
  (rirbwp-cnt 0 :type u32)                ; low16=RIRBWP, high16=RINTCNT
  (rirbctl-sts-sz #x00420000 :type u32)   ; byte0=CTL, byte1=STS, byte2=SIZE (42h=256)
  (rirb-cnt 0 :type u32)                  ; responses pushed since last interrupt
  ;; Immediate command
  (icoi 0 :type u32)
  (icii 0 :type u32)
  (icis 0 :type u32)
  ;; DMA position buffer
  (dplbase 0 :type u32)
  (dpubase 0 :type u32)
  ;; 8 Stream Descriptors
  (sd-ctl-sts (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (sd-lpib (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (sd-cbl (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (sd-lvi (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (sd-fmt (make-array 8 :element-type 'u32 :initial-element #x0080) :type (simple-array u32 (8)))
  (sd-bdpl (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (sd-bdpu (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  ;; Per-stream active BDL tracking
  (st-bdl-idx (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (st-bdl-off (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  ;; Built-in Codec (CAD 0) widget state (NIDs 0..5)
  (codec-pwr (make-array 6 :element-type 'u32 :initial-element 0) :type (simple-array u32 (6)))
  (codec-fmt (make-array 6 :element-type 'u32 :initial-element #x0011) :type (simple-array u32 (6)))
  (codec-strm (make-array 6 :element-type 'u32 :initial-element 0) :type (simple-array u32 (6)))
  (codec-amp-l (make-array 6 :element-type 'u32 :initial-element #x4A) :type (simple-array u32 (6)))
  (codec-amp-r (make-array 6 :element-type 'u32 :initial-element #x4A) :type (simple-array u32 (6)))
  (codec-pin (make-array 6 :element-type 'u32 :initial-element #x40) :type (simple-array u32 (6)))
  (codec-cfg (make-array 6 :element-type 'u32 :initial-element 0) :type (simple-array u32 (6)))
  ;; Output & diagnostics
  (last-l 0 :type s32)
  (last-r 0 :type s32)
  (frames-played 0 :type u64)
  (verbs-handled 0 :type u64))

;;; ---- Machine / test hooks -------------------------------------------------------------------

(declaim (notinline hda-dma-read8 hda-dma-write8 hda-sample-out))

(defun hda-dma-read8 (h pa)
  (declare (type hda h) (type u64 pa) (ignore h))
  (dev-dma-read8 pa))

(defun hda-dma-write8 (h pa v)
  (declare (type hda h) (type u64 pa) (type u32 v) (ignore h))
  (dev-dma-write8 pa (logand v #xFF))
  nil)

(defun hda-sample-out (h l r)
  "Called for each rendered 16-bit signed stereo PCM frame (L, R)."
  (declare (type hda h) (type s32 l r) (ignore h l r))
  nil)

(defun dma-rd16 (h pa)
  (declare (type hda h) (type u64 pa))
  (logior (hda-dma-read8 h pa) (ash (hda-dma-read8 h (+ pa 1)) 8)))

(defun dma-rd32 (h pa)
  (declare (type hda h) (type u64 pa))
  (logior (dma-rd16 h pa) (ash (dma-rd16 h (+ pa 2)) 16)))

(defun dma-rd64 (h pa)
  (declare (type hda h) (type u64 pa))
  (logior (dma-rd32 h pa) (ash (dma-rd32 h (+ pa 4)) 32)))

(defun dma-wr32 (h pa v)
  (declare (type hda h) (type u64 pa) (type u32 v))
  (dotimes (i 4) (hda-dma-write8 h (+ pa i) (logand (ash v (- (* 8 i))) #xFF)))
  nil)

;;; ---- Interrupts ([INTEL-HDA] 3.3.14-3.3.15) -------------------------------------------------

(defun hda-intsts (h)
  "Compute INTSTS dynamically from stream SDnSTS, RIRBSTS, CORBSTS, and STATESTS."
  (declare (type hda h))
  (let ((sis 0) (cis 0))
    (declare (type u32 sis cis))
    (dotimes (s +hda-streams+)
      (let ((w (aref (hda-sd-ctl-sts h) s)))
        (declare (type u32 w))
        (when (or (and (logbitp 26 w) (logbitp 2 w))   ; BCIS & IOCE
                  (and (logbitp 27 w) (logbitp 3 w))   ; FIFOE & FEIE
                  (and (logbitp 28 w) (logbitp 4 w)))  ; DESE & DEIE
          (setq sis (logior sis (ash 1 s))))))
    (let ((rctl (logand (hda-rirbctl-sts-sz h) #xFF))
          (rsts (ldb (byte 8 8) (hda-rirbctl-sts-sz h)))
          (cctl (logand (hda-corbctl-sts-sz h) #xFF))
          (csts (ldb (byte 8 8) (hda-corbctl-sts-sz h)))
          (wake (logand (hda-wakeen-statests h) #xFFFF))
          (sstat (ldb (byte 16 16) (hda-wakeen-statests h))))
      (declare (type u32 rctl rsts cctl csts wake sstat))
      (when (or (and (logbitp 0 rctl) (logbitp 0 rsts)) ; RINTCTL & RINTFL
                (and (logbitp 2 rctl) (logbitp 2 rsts)) ; RIRBOIC & RIRBOIS
                (and (logbitp 0 cctl) (logbitp 0 csts)) ; CMEIE & CMEI
                (/= (logand wake sstat) 0))
        (setq cis #x40000000)))
    (let ((gis (if (or (/= (logand sis (hda-intctl h)) 0)
                       (and (/= cis 0) (logbitp 30 (hda-intctl h))))
                   #x80000000 0)))
      (declare (type u32 gis))
      (logior gis cis sis))))

(defun hda-irq-update (h)
  (declare (type hda h))
  (let ((sts (hda-intsts h)))
    (declare (type u32 sts))
    (setf (dev-irq h) (if (and (logbitp 31 (hda-intctl h)) (logbitp 31 sts)) 1 0)))
  nil)

(defun hda-line (h)
  (declare (type hda h))
  (dev-irq h))

;;; ---- Built-in HDA Codec Responder (CAD 0, [INTEL-HDA] Section 7.3) --------------------------

(defun hda-codec-reset (h)
  (declare (type hda h))
  (dotimes (n 6)
    (setf (aref (hda-codec-pwr h) n) 0
          (aref (hda-codec-fmt h) n) #x0011 ; 48 kHz, 16-bit, 2 ch
          (aref (hda-codec-strm h) n) 0
          (aref (hda-codec-amp-l h) n) #x4A
          (aref (hda-codec-amp-r h) n) #x4A
          (aref (hda-codec-pin h) n) 0
          (aref (hda-codec-cfg h) n) 0))
  (setf (aref (hda-codec-pin h) 3) #x40   ; Line Out enabled
        (aref (hda-codec-pin h) 5) #x20   ; Line In enabled
        ;; Default Configuration registers ([INTEL-HDA] 7.3.3.31)
        (aref (hda-codec-cfg h) 3) #x01014010 ; Rear Green 1/8" Line Out
        (aref (hda-codec-cfg h) 5) #x01813020) ; Rear Blue 1/8" Line In
  nil)

(defun hda-codec-param (nid param)
  "Answer GET_PARAMETER (verb F00h) for NID 0..5 ([INTEL-HDA] 7.3.4)."
  (declare (type u32 nid param))
  (case param
    (#x00 (if (= nid 0) #x80862800 0))    ; Vendor/Device ID
    (#x02 (if (= nid 0) #x00100101 0))    ; Revision ID 1.0
    (#x04 (case nid (0 #x00010001) (1 #x00020004) (t 0))) ; Subordinate Node Count
    (#x05 (if (= nid 1) #x00000001 0))    ; Function Group Type: Audio
    (#x08 (if (= nid 1) #x00010C0C 0))    ; Audio Function Group Capabilities
    (#x09 (case nid                       ; Audio Widget Capabilities
            (2 #x0000001D)                ; Audio Output (DAC): stereo, out amp, fmt override
            (3 #x00400181)                ; Pin Complex: stereo, conn list, unsol
            (4 #x0010001D)                ; Audio Input (ADC): stereo, in amp, fmt override
            (5 #x00400081)                ; Pin Complex: stereo
            (t 0)))
    (#x0A #x000E07FF)                     ; Supported PCM Sizes & Rates (16/20/24b, 8..192 kHz)
    (#x0B #x00000001)                     ; Supported Stream Formats (PCM)
    (#x0C (case nid (3 #x00000014) (5 #x00000024) (t 0))) ; Pin Capabilities (Out/In + Presence Detect)
    (#x0D #x00034A4A)                     ; Input Amp Capabilities (0..74 steps, mute capable)
    (#x0E (if (= nid 3) 1 0))             ; Connection List Length (Pin 3 -> DAC 2)
    (#x0F #x00000009)                     ; Supported Power States (D0, D3)
    (#x12 #x00034A4A)                     ; Output Amp Capabilities
    (t 0)))

(defun hda-exec-verb (h cmd)
  "Execute a 32-bit HDA codec command (CAD:4, NID:8, Verb+Payload:20) -> 32-bit response."
  (declare (type hda h) (type u32 cmd))
  (let ((cad (ldb (byte 4 28) cmd))
        (nid (ldb (byte 7 20) cmd))
        (v20 (logand cmd #xFFFFF)))
    (declare (type u32 cad nid v20))
    (when (or (/= cad 0) (>= nid 6)) (return-from hda-exec-verb 0))
    (setf (hda-verbs-handled h) (+ (hda-verbs-handled h) 1))
    (let ((v4 (ldb (byte 4 16) v20))      ; 4-bit verb ID (for 16-bit payload verbs)
          (v12 (ldb (byte 12 8) v20))     ; 12-bit verb ID (for 8-bit payload verbs)
          (p16 (logand v20 #xFFFF))
          (p8 (logand v20 #xFF)))
      (declare (type u32 v4 v12 p16 p8))
      (cond
        ((= v4 #xA) (aref (hda-codec-fmt h) nid)) ; Get Converter Format
        ((= v4 #x2) (setf (aref (hda-codec-fmt h) nid) p16) 0) ; Set Converter Format
        ((= v4 #xB)                       ; Get Amplifier Gain/Mute
         (if (logbitp 13 p16) (aref (hda-codec-amp-l h) nid) (aref (hda-codec-amp-r h) nid)))
        ((= v4 #x3)                       ; Set Amplifier Gain/Mute
         (let ((gain (logand p16 #xFF)))
           (declare (type u32 gain))
           (when (logbitp 13 p16) (setf (aref (hda-codec-amp-l h) nid) gain))
           (when (logbitp 12 p16) (setf (aref (hda-codec-amp-r h) nid) gain)))
         0)
        ((= v12 #xF00) (hda-codec-param nid p8)) ; Get Parameter
        ((= v12 #xF02) (if (and (= nid 3) (= p8 0)) 2 0)) ; Get Connection List Entry (Pin 3 -> NID 2)
        ((= v12 #xF05) (let ((ps (aref (hda-codec-pwr h) nid))) (declare (type u32 ps)) (logior ps (ash ps 4))))
        ((= v12 #x705) (setf (aref (hda-codec-pwr h) nid) (logand p8 #xF)) 0)
        ((= v12 #xF06) (aref (hda-codec-strm h) nid)) ; Get Converter Stream/Channel
        ((= v12 #x706) (setf (aref (hda-codec-strm h) nid) p8) 0)
        ((= v12 #xF07) (aref (hda-codec-pin h) nid))  ; Get Pin Widget Control
        ((= v12 #x707) (setf (aref (hda-codec-pin h) nid) p8) 0)
        ((= v12 #xF09) #x80000000)                    ; Get Pin Sense: Presence Detect = 1
        ((= v12 #xF1C) (aref (hda-codec-cfg h) nid))  ; Get Configuration Default
        ((and (>= v12 #x71C) (<= v12 #x71F))          ; Set Configuration Default byte 0..3
         (let ((sh (* 8 (- v12 #x71C))))
           (declare (type u32 sh))
           (setf (aref (hda-codec-cfg h) nid) (dpb p8 (byte 8 sh) (aref (hda-codec-cfg h) nid))))
         0)
        ((= v12 #x7FF) (hda-codec-reset h) 0)         ; Function Reset
        (t 0)))))

;;; ---- CORB / RIRB Engine ([INTEL-HDA] 4.4) ---------------------------------------------------

(defun hda-rirb-push (h resp cad)
  "Push 64-bit response (RESP, CAD) into RIRB ring when RIRBDMAEN=1."
  (declare (type hda h) (type u32 resp cad))
  (when (logbitp 1 (hda-rirbctl-sts-sz h)) ; RIRBDMAEN
    (let* ((wp (logand (+ (logand (hda-rirbwp-cnt h) #xFF) 1) #xFF))
           (base (logior (logand (hda-rirblbase h) #xFFFFFF80) (ash (hda-rirbubase h) 32)))
           (epa (+ base (* 8 wp)))
           (rintcnt (max 1 (ldb (byte 8 16) (hda-rirbwp-cnt h)))))
      (declare (type u32 wp rintcnt) (type u64 base epa))
      (dma-wr32 h epa resp)
      (dma-wr32 h (+ epa 4) (logand cad #xF))
      (setf (hda-rirbwp-cnt h) (dpb wp (byte 8 0) (hda-rirbwp-cnt h))
            (hda-rirb-cnt h) (+ (hda-rirb-cnt h) 1))
      (when (>= (hda-rirb-cnt h) rintcnt)
        (setf (hda-rirb-cnt h) 0
              (hda-rirbctl-sts-sz h) (logior (hda-rirbctl-sts-sz h) #x00000100)) ; RINTFL
        (hda-irq-update h))))
  nil)

(defun hda-corb-run (h)
  "Drain pending CORB entries from CORBRP to CORBWP while CORBRUN=1."
  (declare (type hda h))
  (when (logbitp 1 (hda-corbctl-sts-sz h)) ; CORBRUN
    (let ((rp (ldb (byte 8 16) (hda-corbwp-rp h)))
          (wp (logand (hda-corbwp-rp h) #xFF))
          (base (logior (logand (hda-corblbase h) #xFFFFFF80) (ash (hda-corbubase h) 32)))
          (steps 0))
      (declare (type u32 rp wp steps) (type u64 base))
      (loop while (and (/= rp wp) (< steps +hda-max-verbs+)) do
        (setq rp (logand (+ rp 1) #xFF) steps (+ steps 1))
        (let* ((cmd (dma-rd32 h (+ base (* 4 rp))))
               (cad (ldb (byte 4 28) cmd))
               (resp (hda-exec-verb h cmd)))
          (declare (type u32 cmd cad resp))
          (hda-rirb-push h resp cad)))
      (setf (hda-corbwp-rp h) (dpb rp (byte 8 16) (hda-corbwp-rp h)))))
  nil)

;;; ---- Stream DMA Engine ([INTEL-HDA] 4.5) ----------------------------------------------------

(defun hda-stream-reset (h s)
  (declare (type hda h) (type u32 s))
  (setf (aref (hda-sd-ctl-sts h) s) 0
        (aref (hda-sd-lpib h) s) 0
        (aref (hda-sd-cbl h) s) 0
        (aref (hda-sd-lvi h) s) 0
        (aref (hda-sd-fmt h) s) #x0080
        (aref (hda-sd-bdpl h) s) 0
        (aref (hda-sd-bdpu h) s) 0
        (aref (hda-st-bdl-idx h) s) 0
        (aref (hda-st-bdl-off h) s) 0)
  (hda-irq-update h))

(defun hda-step-stream (h s bytes)
  "Advance running HDA stream S by BYTES bytes along its cyclic BDL."
  (declare (type hda h) (type u32 s bytes))
  (let ((ctl (aref (hda-sd-ctl-sts h) s))
        (cbl (aref (hda-sd-cbl h) s))
        (lvi (logand (aref (hda-sd-lvi h) s) #xFF)))
    (declare (type u32 ctl cbl lvi))
    (when (or (not (logbitp 1 ctl)) (= cbl 0) (logbitp s (hda-ssync h)))
      (return-from hda-step-stream nil))
    (let* ((bdl-base (logior (logand (aref (hda-sd-bdpl h) s) #xFFFFFF80)
                             (ash (aref (hda-sd-bdpu h) s) 32)))
           (idx (aref (hda-st-bdl-idx h) s))
           (off (aref (hda-st-bdl-off h) s))
           (lpib (aref (hda-sd-lpib h) s))
           (left bytes)
           (steps 0)
           (out-p (>= s +hda-out-first+)))
      (declare (type u64 bdl-base) (type u32 idx off lpib left steps))
      (loop while (and (> left 0) (< steps 64)) do
        (setq steps (+ steps 1))
        (let* ((epa (+ bdl-base (* 16 idx)))
               (bpa (dma-rd64 h epa))
               (blen (dma-rd32 h (+ epa 8)))
               (bflg (dma-rd32 h (+ epa 12))))
          (declare (type u64 epa bpa) (type u32 blen bflg))
          (when (= blen 0) (return))
          (let ((chunk (min left (- blen off))))
            (declare (type u32 chunk))
            (if out-p
                ;; Read 16-bit stereo PCM frames (4 bytes/frame)
                (let ((pos 0))
                  (declare (type u32 pos))
                  (loop while (<= (+ pos 4) chunk) do
                    (let ((l (sext 16 (dma-rd16 h (+ bpa off pos))))
                          (r (sext 16 (dma-rd16 h (+ bpa off pos 2)))))
                      (declare (type s32 l r))
                      (setf (hda-last-l h) l (hda-last-r h) r
                            (hda-frames-played h) (+ (hda-frames-played h) 1))
                      (hda-sample-out h l r))
                    (setq pos (+ pos 4))))
                ;; Input stream: write silence
                (dotimes (k chunk) (hda-dma-write8 h (+ bpa off k) 0)))
            (setq off (+ off chunk) left (- left chunk) lpib (+ lpib chunk))
            (when (>= lpib cbl) (setq lpib (mod lpib cbl)))
            (when (>= off blen)
              (when (logbitp 0 bflg)      ; IOC
                (setf (aref (hda-sd-ctl-sts h) s) (logior (aref (hda-sd-ctl-sts h) s) +sd-sts-bcis+)))
              (setq off 0 idx (if (>= idx lvi) 0 (+ idx 1)))))))
      (setf (aref (hda-st-bdl-idx h) s) idx
            (aref (hda-st-bdl-off h) s) off
            (aref (hda-sd-lpib h) s) lpib)
      ;; Update DMA Position Buffer if DPLBASE.EN (bit 0) is set
      (when (logbitp 0 (hda-dplbase h))
        (let ((dpbase (logior (logand (hda-dplbase h) #xFFFFFF80) (ash (hda-dpubase h) 32))))
          (declare (type u64 dpbase))
          (dma-wr32 h (+ dpbase (* 8 s)) lpib)))
      (hda-irq-update h)))
  nil)

(defun hda-step (h frames)
  "Advance wall clock and all active HDA streams by FRAMES stereo 16-bit frames."
  (declare (type hda h) (type u32 frames))
  (when (logbitp 0 (hda-gctl h))
    ;; WALCLK runs at 24 MHz (500 ticks per 48 kHz frame)
    (setf (hda-walclk h) (wrap 32 (+ (hda-walclk h) (* frames 500))))
    (let ((bytes (* frames 4)))
      (declare (type u32 bytes))
      (dotimes (s +hda-streams+) (hda-step-stream h s bytes))))
  nil)

;;; ---- Controller Reset ([INTEL-HDA] 3.3.7) ---------------------------------------------------

(defun hda-ctrl-reset (h)
  (declare (type hda h))
  (setf (hda-gctl h) 0 (hda-wakeen-statests h) 0 (hda-gsts h) 0 (hda-intctl h) 0
        (hda-walclk h) 0 (hda-ssync h) 0
        (hda-corblbase h) 0 (hda-corbubase h) 0 (hda-corbwp-rp h) 0 (hda-corbctl-sts-sz h) #x00420000
        (hda-rirblbase h) 0 (hda-rirbubase h) 0 (hda-rirbwp-cnt h) 0 (hda-rirbctl-sts-sz h) #x00420000
        (hda-rirb-cnt h) 0 (hda-icoi h) 0 (hda-icii h) 0 (hda-icis h) 0
        (hda-dplbase h) 0 (hda-dpubase h) 0)
  (dotimes (s +hda-streams+) (hda-stream-reset h s))
  (hda-codec-reset h)
  (hda-irq-update h))

;;; ---- Declarative MMIO Register Map ([INTEL-HDA] Table 50) -----------------------------------

(defdevice hda :size #x2000 :width 32 :order :le :lanes t :state (hda h :declared t)
  :rest 0)

(defdevreg hda gcap-ver #x00 :access :ro :read #x01004401) ; VMAJ=1, VMIN=0, GCAP=4401h (4 ISS, 4 OSS, 64OK)
(defdevreg hda pay      #x04 :access :ro :read #x001D003C) ; INPAY=001Dh, OUTPAY=003Ch
(defdevreg hda gctl     #x08 :place (hda-gctl h) :keep #x00000103
  :write ((cond
            ((not (logbitp 0 (hda-gctl h))) (hda-ctrl-reset h))
            ((and (not (logbitp 0 old)) (logbitp 0 (hda-gctl h)))
             ;; Exiting CRST: report Codec 0 present in STATESTS bit 0 (word bit 16)
             (setf (hda-wakeen-statests h) (logior (hda-wakeen-statests h) #x00010000))
             (hda-irq-update h)))))
(defdevreg hda wakeen-statests #x0C :place (hda-wakeen-statests h)
  :fields ((wakeen 0 16) (statests 16 16 :w1c))
  :write ((hda-irq-update h)))
(defdevreg hda gsts     #x10 :place (hda-gsts h) :fields ((rsv0 0 1 :ro) (fsts 1 1 :w1c) (rsv1 2 30 :ro)))
(defdevreg hda intctl   #x20 :place (hda-intctl h) :keep #xC00000FF :write ((hda-irq-update h)))
(defdevreg hda intsts   #x24 :access :ro :read (hda-intsts h))
(defdevreg hda walclk   #x30 :place (hda-walclk h) :access :ro :moves t)
(defdevreg hda ssync    #x38 :place (hda-ssync h) :keep #x000000FF)

;; CORB registers (40h..4Fh)
(defdevreg hda corblbase #x40 :place (hda-corblbase h) :keep #xFFFFFF80)
(defdevreg hda corbubase #x44 :place (hda-corbubase h))
(defdevreg hda corbwp-rp #x48 :place (hda-corbwp-rp h)
  :fields ((corbwp 0 8) (rsv0 8 8 :ro) (corbrp 16 8 :ro) (rsv1 24 7 :ro) (corbrprst 31 1))
  :write ((when (logbitp 31 (hda-corbwp-rp h))
            (setf (hda-corbwp-rp h) (dpb 0 (byte 8 16) (hda-corbwp-rp h))))
          (when (/= (logand mask #xFFFF) 0) (hda-corb-run h))))
(defdevreg hda corbctl-sts-sz #x4C :place (hda-corbctl-sts-sz h) :reset #x00420000
  :fields ((cmeie 0 1) (corbrun 1 1) (rsv0 2 6 :ro) (cmei 8 1 :w1c) (rsv1 9 7 :ro)
           (corbsize 16 2) (rsv2 18 2 :ro) (corbszcap 20 4 :ro) (rsv3 24 8 :ro))
  :write ((when (logbitp 1 (hda-corbctl-sts-sz h)) (hda-corb-run h))
          (hda-irq-update h)))

;; RIRB registers (50h..5Fh)
(defdevreg hda rirblbase #x50 :place (hda-rirblbase h) :keep #xFFFFFF80)
(defdevreg hda rirbubase #x54 :place (hda-rirbubase h))
(defdevreg hda rirbwp-cnt #x58 :place (hda-rirbwp-cnt h)
  :fields ((rirbwp 0 8 :ro) (rsv0 8 7 :ro) (rirbwprst 15 1 :act ((setf (hda-rirbwp-cnt h) (dpb 0 (byte 8 0) (hda-rirbwp-cnt h)))))
           (rintcnt 16 8) (rsv1 24 8 :ro)))
(defdevreg hda rirbctl-sts-sz #x5C :place (hda-rirbctl-sts-sz h) :reset #x00420000
  :fields ((rintctl 0 1) (rirbdmaen 1 1) (rirboic 2 1) (rsv0 3 5 :ro)
           (rintfl 8 1 :w1c) (rsv1 9 1 :ro) (rirbois 10 1 :w1c) (rsv2 11 5 :ro)
           (rirbsize 16 2) (rsv3 18 2 :ro) (rirbszcap 20 4 :ro) (rsv4 24 8 :ro))
  :write ((hda-irq-update h)))

;; Immediate Command Interface (60h..6Bh)
(defdevreg hda icoi #x60 :place (hda-icoi h))
(defdevreg hda icii #x64 :place (hda-icii h) :access :ro)
(defdevreg hda icis #x68 :place (hda-icis h)
  :fields ((icb 0 1 :act ((setf (hda-icii h) (hda-exec-verb h (hda-icoi h))
                                (hda-icis h) (logior (logand (hda-icis h) (lognot 1)) 2))))
           (irv 1 1 :w1c) (rsv 2 30 :ro)))

;; DMA Position Buffer (70h..77h)
(defdevreg hda dplbase #x70 :place (hda-dplbase h) :keep #xFFFFFF81)
(defdevreg hda dpubase #x74 :place (hda-dpubase h))

;; 8 Stream Descriptors (0..3 Input at 80h..E0h, 4..7 Output at 100h..160h, stride 20h)
(defdevreg hda sd-ctl-sts (#x80 :count 8 :stride #x20) :place (aref (hda-sd-ctl-sts h) i)
  :fields ((srst 0 1) (run 1 1) (ioce 2 1) (feie 3 1) (deie 4 1) (rsv0 5 11 :ro)
           (stripe 16 2) (tp 18 1) (dir 19 1) (strm 20 4)
           (rsv1 24 2 :ro) (bcis 26 1 :w1c) (fifoe 27 1 :w1c) (dese 28 1 :w1c) (fifordy 29 1 :ro) (rsv2 30 2 :ro))
  :write ((cond
            ((logbitp 0 (aref (hda-sd-ctl-sts h) i))
             (hda-stream-reset h i)
             (setf (aref (hda-sd-ctl-sts h) i) +sd-ctl-srst+))
            ((logbitp 1 (aref (hda-sd-ctl-sts h) i))
             (setf (aref (hda-sd-ctl-sts h) i) (logior (aref (hda-sd-ctl-sts h) i) +sd-sts-fifordy+)))
            (t
             (setf (aref (hda-sd-ctl-sts h) i) (logand (aref (hda-sd-ctl-sts h) i) (lognot +sd-sts-fifordy+)))))
          (hda-irq-update h)))
(defdevreg hda sd-lpib (#x84 :count 8 :stride #x20) :place (aref (hda-sd-lpib h) i) :access :ro)
(defdevreg hda sd-cbl  (#x88 :count 8 :stride #x20) :place (aref (hda-sd-cbl h) i))
(defdevreg hda sd-lvi  (#x8C :count 8 :stride #x20) :place (aref (hda-sd-lvi h) i)
  :fields ((lvi 0 8) (rsv0 8 8 :ro) (fifow 16 16 :ro)))
(defdevreg hda sd-fmt  (#x90 :count 8 :stride #x20) :place (aref (hda-sd-fmt h) i) :reset #x00000080
  :fields ((fifos 0 16 :ro) (fmt 16 16)))
(defdevreg hda sd-bdpl (#x98 :count 8 :stride #x20) :place (aref (hda-sd-bdpl h) i) :keep #xFFFFFF80)
(defdevreg hda sd-bdpu (#x9C :count 8 :stride #x20) :place (aref (hda-sd-bdpu h) i))

(define-device-access hda :read hda-read :write hda-write :parts (hda-read-part hda-write-part))

(defun hda-reset (h)
  "Full power-on reset of the Intel HDA controller and built-in codec."
  (declare (type hda h))
  (dev-reset h)
  (setf (hda-last-l h) 0 (hda-last-r h) 0 (hda-frames-played h) 0 (hda-verbs-handled h) 0)
  (hda-ctrl-reset h))
