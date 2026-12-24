;;;; ym2610.lisp - Yamaha YM2610 (OPNB): 4-ch 4-op FM + 3-ch SSG + 6-ch ADPCM-A + 1-ch ADPCM-B + Timers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared sound synthesizer used by SNK Neo Geo MVS/AES and Taito F2/B/Z arcade boards.
;;;;
;;;; 4-port interface (port 0..3):
;;;;   Port 0 W: Bank A address (00h..FFh)   | R: Status 0 (bit 1=Timer B, bit 0=Timer A)
;;;;   Port 1 W: Bank A data                 | R: SSG register read (00h..0Fh via dev.audio.ay8910)
;;;;   Port 2 W: Bank B address (00h..FFh)   | R: Status 1 (bit 7=ADPCM-B end, bits 5..0=ADPCM-A end)
;;;;   Port 3 W: Bank B data                 | R: Status 1 (mirror)

(in-package :dev.audio.ym2610)

(declaim (notinline ym2610-adpcma-read ym2610-adpcmb-read))

(defun ym2610-adpcma-read (addr)
  "read one byte from ADPCM-A sample ROM (redefined by machines)"
  (declare (type u32 addr) (ignore addr))
  0)

(defun ym2610-adpcmb-read (addr)
  "read one byte from ADPCM-B sample ROM (redefined by machines)"
  (declare (type u32 addr) (ignore addr))
  0)

(declaim (type (simple-array u8 (256)) *opnb-regs-a* *opnb-regs-b*)
         (type (simple-array u32 (16)) *opnb-phase* *opnb-pinc*)
         (type (simple-array u16 (16)) *opnb-eg*)
         (type (simple-array u8 (16)) *opnb-eg-state*)
         (type (simple-array s16 (4)) *opnb-fb0* *opnb-fb1*)
         (type (simple-array u16 (49)) *opnb-adpcma-step*)
         (type (simple-array s8 (16)) *opnb-adpcma-idx*)
         (type (simple-array u8 (6)) *opnb-aa-on* *opnb-aa-step* *opnb-aa-nib* *opnb-aa-pan* *opnb-aa-vol*)
         (type (simple-array u32 (6)) *opnb-aa-pos* *opnb-aa-end*)
         (type (simple-array s32 (6)) *opnb-aa-acc*)
         (type fm-timers *opnb-timers*)
         (type u8 *opnb-addr-a* *opnb-addr-b* *opnb-status0* *opnb-status1*
               *opnb-flag-mask* *opnb-eg-div* *opnb-aa-div* *opnb-aa-tl* *opnb-ssg-halves*
               *opnb-ab-on* *opnb-ab-rep* *opnb-ab-pan* *opnb-ab-vol* *opnb-ab-nib*)
         (type u16 *opnb-ab-deltan* *opnb-eg-cnt*)
         (type u32 *opnb-ab-pos* *opnb-ab-start* *opnb-ab-end* *opnb-ab-frac* *opnb-ab-step*)
         (type s32 *opnb-ab-acc* *opnb-out-l* *opnb-out-r*)
         (type u64 *opnb-writes*))

;; YM2610 ADPCM-A 49-entry step size table (standard Yamaha/Dialogic 12-bit scale)
(defparameter *opnb-adpcma-step*
  (make-array 49 :element-type 'u16
              :initial-contents
              '(  16   17   19   21   23   25   28   31   34   37   41   45   50   55   60   66
                  73   80   88   97  107  118  130  143  157  173  190  209  230  253  279  307
                 337  371  408  449  494  544  598  658  724  796  876  963 1060 1166 1282 1411
                1552)))

(defparameter *opnb-adpcma-idx*
  (make-array 16 :element-type 's8
              :initial-contents '(-1 -1 -1 -1 2 5 7 9 -1 -1 -1 -1 2 5 7 9)))

(defparameter *opnb-regs-a* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *opnb-regs-b* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *opnb-phase* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *opnb-pinc* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *opnb-eg* (make-array 16 :element-type 'u16 :initial-element 1023))
(defparameter *opnb-eg-state* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *opnb-fb0* (make-array 4 :element-type 's16 :initial-element 0))
(defparameter *opnb-fb1* (make-array 4 :element-type 's16 :initial-element 0))

;; 6 ADPCM-A channels
(defparameter *opnb-aa-on*   (make-array 6 :element-type 'u8  :initial-element 0))
(defparameter *opnb-aa-step* (make-array 6 :element-type 'u8  :initial-element 0))
(defparameter *opnb-aa-nib*  (make-array 6 :element-type 'u8  :initial-element 0))
(defparameter *opnb-aa-pan*  (make-array 6 :element-type 'u8  :initial-element 3))
(defparameter *opnb-aa-vol*  (make-array 6 :element-type 'u8  :initial-element 0))
(defparameter *opnb-aa-pos*  (make-array 6 :element-type 'u32 :initial-element 0))
(defparameter *opnb-aa-end*  (make-array 6 :element-type 'u32 :initial-element 0))
(defparameter *opnb-aa-acc*  (make-array 6 :element-type 's32 :initial-element 0))

(defparameter *opnb-timers* (make-fm-timers))
(defparameter *opnb-addr-a* 0)
(defparameter *opnb-addr-b* 0)
(defparameter *opnb-status0* 0)
(defparameter *opnb-status1* 0)
(defparameter *opnb-flag-mask* 0)
(defparameter *opnb-eg-div* 0)
(defparameter *opnb-eg-cnt* 0)                    ; the clocks of the envelopes
(defparameter *opnb-aa-div* 0)
(defparameter *opnb-aa-tl* 0)
(defparameter *opnb-ssg-halves* 0)

;; 1 ADPCM-B Delta-T channel
(defparameter *opnb-ab-on* 0)
(defparameter *opnb-ab-rep* 0)
(defparameter *opnb-ab-pan* 3)
(defparameter *opnb-ab-vol* 0)
(defparameter *opnb-ab-nib* 0)
(defparameter *opnb-ab-deltan* 0)
(defparameter *opnb-ab-pos* 0)
(defparameter *opnb-ab-start* 0)
(defparameter *opnb-ab-end* 0)
(defparameter *opnb-ab-frac* 0)
(defparameter *opnb-ab-step* 127)
(defparameter *opnb-ab-acc* 0)

(defparameter *opnb-out-l* 0)
(defparameter *opnb-out-r* 0)
(defparameter *opnb-writes* 0)

(defun ym2610-reset ()
  "reset YM2610 FM, SSG (dev.audio.ay8910), ADPCM-A/B, timers and stereo output"
  (ay-reset)
  (dotimes (i 256)
    (setf (aref *opnb-regs-a* i) 0
          (aref *opnb-regs-b* i) 0))
  (dotimes (i 16)
    (setf (aref *opnb-phase* i) 0
          (aref *opnb-pinc* i) 0
          (aref *opnb-eg* i) 1023
          (aref *opnb-eg-state* i) 0))
  (dotimes (ch 4)
    (setf (aref *opnb-fb0* ch) 0 (aref *opnb-fb1* ch) 0))
  (dotimes (ch 6)
    (setf (aref *opnb-aa-on* ch) 0 (aref *opnb-aa-step* ch) 0
          (aref *opnb-aa-nib* ch) 0 (aref *opnb-aa-pan* ch) 3
          (aref *opnb-aa-vol* ch) 0 (aref *opnb-aa-pos* ch) 0
          (aref *opnb-aa-end* ch) 0 (aref *opnb-aa-acc* ch) 0))
  (fm-timers-reset *opnb-timers*)
  (setq *opnb-addr-a* 0 *opnb-addr-b* 0 *opnb-status0* 0 *opnb-status1* 0
        *opnb-flag-mask* 0
        *opnb-eg-div* 0 *opnb-eg-cnt* 0 *opnb-aa-div* 0 *opnb-aa-tl* 0 *opnb-ssg-halves* 0
        *opnb-ab-on* 0 *opnb-ab-rep* 0 *opnb-ab-pan* 3 *opnb-ab-vol* 0
        *opnb-ab-nib* 0 *opnb-ab-deltan* 0 *opnb-ab-pos* 0 *opnb-ab-start* 0
        *opnb-ab-end* 0 *opnb-ab-frac* 0 *opnb-ab-step* 127 *opnb-ab-acc* 0
        *opnb-out-l* 0 *opnb-out-r* 0 *opnb-writes* 0)
  nil)

;;; ---- FM Helpers (4 channels: 0=A:ch1, 1=A:ch2, 2=B:ch1, 3=B:ch2) --------------------------------

(defun opnb-ch-reg (ch base)
  "read FM channel register for internal CH (0..3): bank A off 1/2 or bank B off 1/2"
  (declare (type u8 ch base))
  (let ((off (+ base 1 (logand ch 1))))
    (declare (type u8 off))
    (if (< ch 2) (aref *opnb-regs-a* off) (aref *opnb-regs-b* off))))

(defun opnb-op-reg (ch slot base)
  "read FM operator register for internal CH (0..3) and SLOT (0..3)"
  (declare (type u8 ch slot base))
  ;; OPN slot order in register space: 0->+0, 1->+8, 2->+4, 3->+12
  (let ((off (+ base (* (fm-reg-slot slot) 4) 1 (logand ch 1))))
    (declare (type u8 off))
    (if (< ch 2) (aref *opnb-regs-a* off) (aref *opnb-regs-b* off))))

(defun opnb-update-pinc (ch)
  (declare (type u8 ch))
  (let* ((fn-lo (opnb-ch-reg ch #xA0))
         (fn-hi (opnb-ch-reg ch #xA4))
         (fnum (logior fn-lo (ash (logand fn-hi #x07) 8)))
         (block (logand (ash fn-hi -3) 7))
         ;; the OPN's 20-bit increment ([MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:357-373)
         (base (ash (ash (the u32 fnum) block) -1))
         (kc (fm-keycode fnum block)))
    (declare (type u8 fn-lo fn-hi block kc) (type u16 fnum) (type u32 base))
    (dotimes (s 4)
      (let* ((op (+ (* ch 4) s))
             (mul (logand (opnb-op-reg ch s #x30) #x0F))
             (dt (logand (ash (opnb-op-reg ch s #x30) -4) 7)))
        (declare (type u8 op mul dt))
        (setf (aref *opnb-pinc* op) (logand (fm-mul-inc (fm-detune base dt kc) mul) #xFFFFF)))))
  nil)

;; key scaling: the key code, shifted by KS (bits 7-6 of 50h), is added to twice a rate ([MAME]
;; 3rdparty/ymfm/src/ymfm_opn.cpp:304, 338)
(defun opnb-ksr (ch slot)
  "what the note of channel CH adds to twice the rates of operator SLOT"
  (declare (type u8 ch slot))
  (let ((hi (opnb-ch-reg ch #xA4)))
    (declare (type u8 hi))
    (ash (fm-keycode (logior (opnb-ch-reg ch #xA0) (ash (logand hi 7) 8)) (logand (ash hi -3) 7))
         (- (logxor (ash (opnb-op-reg ch slot #x50) -6) 3)))))

;; the connections are this chip's own, not the OPM's eight: for each, what modulates the operators 1, 2 and 3, and
;; what is heard
(deffm opnb-fm (ch 4 slot 4)
  (:algorithm (logand (opnb-ch-reg ch #xB0) 7)
              (((0) (1)   (2)   (3))
               ((0) (0 1) (2)   (3))
               (()  ()    (2 0) (3))
               ((0) ()    (2)   (3))
               (()  ()    (2)   (1 3))
               ((0) (0)   (0)   (1 2 3))
               (()  ()    ()    (1 2 3))
               (()  ()    ()    (0 1 2 3))))
  (:feedback (logand (ash (opnb-ch-reg ch #xB0) -3) 7) 9 *opnb-fb0* *opnb-fb1*)
  (:phase *opnb-phase* *opnb-pinc* -3)
  (:level (logand (opnb-op-reg ch slot #x40) #x7F) *opnb-eg* 1020)
  (:envelope *opnb-eg-state* fm-step-op-eg
             (logand (opnb-op-reg ch slot #x50) #x1F) (logand (opnb-op-reg ch slot #x60) #x1F)
             (logand (opnb-op-reg ch slot #x70) #x1F) (ash (opnb-op-reg ch slot #x80) -4)
             (logand (opnb-op-reg ch slot #x80) #x0F) (opnb-ksr ch slot) *opnb-eg-cnt*))

;;; ---- ADPCM-A (6 channels) & ADPCM-B (Delta-T 1 channel) ----------------------------------------

(defun opnb-adpcma-decode (ch nib)
  "a nibble of ADPCM-A channel CH into its 12-bit accumulator and step"
  (declare (type u8 ch nib))
  (let* ((si (aref *opnb-aa-step* ch))
         (step (aref *opnb-adpcma-step* si))
         (diff (ash (* (the u32 step) (+ (* (logand nib 7) 2) 1)) -3))
         (acc (aref *opnb-aa-acc* ch)))
    (declare (type u8 si) (type u16 step) (type u32 diff) (type s32 acc))
    (setq acc (if (/= (logand nib 8) 0) (- acc (the s32 diff)) (+ acc (the s32 diff))))
    ;; 12 bits that wrap ([MAME] 3rdparty/ymfm/src/ymfm_adpcm.cpp:204-207)
    (setf (aref *opnb-aa-acc* ch) (sext 12 (logand acc #xFFF)))
    (let ((nsi (+ (the s32 si) (the s32 (aref *opnb-adpcma-idx* nib)))))
      (declare (type s32 nsi))
      (when (< nsi 0) (setq nsi 0))
      (when (> nsi 48) (setq nsi 48))
      (setf (aref *opnb-aa-step* ch) nsi)))
  nil)

(defun opnb-end-flag (bit)
  "status 1's end flag BIT, unless register 1Ch masks it"
  (declare (type u8 bit))
  (when (= (logand *opnb-flag-mask* bit) 0)
    (setq *opnb-status1* (logior *opnb-status1* bit)))
  nil)

(defun opnb-adpcmb-decode ()
  "Delta-T: what the 16.16 position goes through in one step, a nibble for each whole one"
  (setq *opnb-ab-frac* (+ *opnb-ab-frac* *opnb-ab-deltan*))
  (loop while (>= *opnb-ab-frac* #x10000) do
    (setq *opnb-ab-frac* (- *opnb-ab-frac* #x10000))
    (let* ((b (ym2610-adpcmb-read *opnb-ab-pos*))
           (nib (if (= *opnb-ab-nib* 0) (ash b -4) (logand b #x0F)))
           (delta (ash (* *opnb-ab-step* (+ (* (logand nib 7) 2) 1)) -3))
           (acc *opnb-ab-acc*))
      (declare (type u8 b nib) (type u32 delta) (type s32 acc))
      (setq acc (if (/= (logand nib 8) 0) (- acc (the s32 delta)) (+ acc (the s32 delta))))
      (when (> acc 32767) (setq acc 32767))
      (when (< acc -32768) (setq acc -32768))
      (setq *opnb-ab-acc* acc)
      ;; Delta-T step scale factor by magnitude nibble (0..3: 0.9, 4: 1.2, 5: 1.6, 6: 2.0, 7: 2.4)
      (let* ((m (logand nib 7))
             (mul (case m (0 57) (1 57) (2 57) (3 57) (4 77) (5 102) (6 128) (t 153)))
             (ns (ash (* *opnb-ab-step* mul) -6)))
        (declare (type u8 m mul) (type u32 ns))
        (when (< ns 127) (setq ns 127))
        (when (> ns 24576) (setq ns 24576))
        (setq *opnb-ab-step* ns))
      (if (= *opnb-ab-nib* 0)
          (setq *opnb-ab-nib* 1)
          (progn
            (setq *opnb-ab-nib* 0
                  *opnb-ab-pos* (+ *opnb-ab-pos* 1))
            (when (> *opnb-ab-pos* *opnb-ab-end*)
              (if (= *opnb-ab-rep* 1)
                  (setq *opnb-ab-pos* *opnb-ab-start* *opnb-ab-step* 127 *opnb-ab-acc* 0)
                  (progn
                    (setq *opnb-ab-on* 0)
                    (opnb-end-flag #x80)))))))) ; ADPCM-B's flag is bit 7
  nil)

;;; ---- Host Register Interface (Ports 0..3) -------------------------------------------------------

(defun ym2610-irq-p ()
  (if (/= (logand *opnb-status0* #x03) 0) 1 0))

(defun ym2610-read (port)
  "read YM2610 port 0..3: 0=Status0, 1=SSG data, 2/3=Status1"
  (declare (type u8 port))
  (opnb-port-read port))

;; the FM registers that both banks have, the voice code reads them; OFFSETS as the OPN's
(defmacro define-opnb-voice-registers (device array first-channel)
  `(progn
     (defdevreg ,device detune-mul (#x30 :count 16) :place (aref ,array (+ #x30 i))
       :write ((opnb-update-pinc ,first-channel) (opnb-update-pinc ,(+ first-channel 1))))
     (defdevreg ,device total-level    (#x40 :count 16) :place (aref ,array (+ #x40 i)))
     (defdevreg ,device scale-attack   (#x50 :count 16) :place (aref ,array (+ #x50 i)))
     (defdevreg ,device decay1         (#x60 :count 16) :place (aref ,array (+ #x60 i)))
     (defdevreg ,device decay2         (#x70 :count 16) :place (aref ,array (+ #x70 i)))
     (defdevreg ,device level1-release (#x80 :count 16) :place (aref ,array (+ #x80 i)))
     ;; A0h..A3h fnum's low byte, A4h..A7h block and fnum's high bits
     (defdevreg ,device frequency (#xA0 :count 8) :place (aref ,array (+ #xA0 i))
       :write ((opnb-update-pinc ,first-channel) (opnb-update-pinc ,(+ first-channel 1))))
     (defdevreg ,device feedback-alg (#xB0 :count 4) :place (aref ,array (+ #xB0 i)))
     (defdevreg ,device pan-sens     (#xB4 :count 4) :place (aref ,array (+ #xB4 i)))))

;; bank A: SSG (shared dev.audio.ay8910), ADPCM-B (Delta-T), the timers, the FM keys and channels 0, 1
(defdevice opnb-a-reg :size #x100 :width 8 :rest-write ((setf (aref *opnb-regs-a* off) v)))
(defdevreg opnb-a-reg ssg (0 :count 16) :place (aref *opnb-regs-a* i) :write ((ay-write-addr i) (ay-write-data v)))
(defdevreg opnb-a-reg delta-control #x10 :place (aref *opnb-regs-a* #x10)
  :write ((when (/= (logand v #x01) 0)
            (setq *opnb-ab-on* 0 *opnb-ab-acc* 0 *opnb-ab-step* 127 *opnb-ab-nib* 0))
          (setq *opnb-ab-rep* (if (/= (logand v #x10) 0) 1 0))
          (when (/= (logand v #x80) 0)
            (setq *opnb-ab-on* 1
                  *opnb-ab-pos* *opnb-ab-start*
                  *opnb-ab-frac* 0 *opnb-ab-nib* 0
                  *opnb-ab-acc* 0 *opnb-ab-step* 127))))
(defdevreg opnb-a-reg delta-pan #x11 :place (aref *opnb-regs-a* #x11) :write ((setq *opnb-ab-pan* (ash v -6))))
(defdevreg opnb-a-reg delta-start (#x12 :count 2) :place (aref *opnb-regs-a* (+ #x12 i))
  :write ((setq *opnb-ab-start* (ash (logior (devreg opnb-a-reg delta-start 0) (ash (devreg opnb-a-reg delta-start 1) 8)) 8))))
(defdevreg opnb-a-reg delta-end (#x14 :count 2) :place (aref *opnb-regs-a* (+ #x14 i))
  :write ((setq *opnb-ab-end* (logior (ash (logior (devreg opnb-a-reg delta-end 0) (ash (devreg opnb-a-reg delta-end 1) 8)) 8) #xFF))))
(defdevreg opnb-a-reg delta-n (#x19 :count 2) :place (aref *opnb-regs-a* (+ #x19 i))
  :write ((setq *opnb-ab-deltan* (logior (devreg opnb-a-reg delta-n 0) (ash (devreg opnb-a-reg delta-n 1) 8)))))
(defdevreg opnb-a-reg delta-volume #x1B :place (aref *opnb-regs-a* #x1B) :write ((setq *opnb-ab-vol* v)))
(defdevreg opnb-a-reg flag-control #x1C :place (aref *opnb-regs-a* #x1C)
  :write ((setq *opnb-flag-mask* v
                *opnb-status1* (logand *opnb-status1* (logxor #xFF v)))))
(defdevreg opnb-a-reg timer-a-high  #x24 :place (aref *opnb-regs-a* #x24) :write ((fm-timers-write-ta-hi *opnb-timers* v)))
(defdevreg opnb-a-reg timer-a-low   #x25 :place (aref *opnb-regs-a* #x25) :write ((fm-timers-write-ta-lo *opnb-timers* v)))
(defdevreg opnb-a-reg timer-b       #x26 :place (aref *opnb-regs-a* #x26) :write ((fm-timers-write-tb *opnb-timers* v)))
(defdevreg opnb-a-reg timer-control #x27 :place (aref *opnb-regs-a* #x27)
  :write ((setq *opnb-status0* (fm-timers-write-ctrl *opnb-timers* v))))
;; bits 2..0: 1, 2 are channels 0, 1 and 5, 6 channels 2, 3; bits 7..4 the slots
(defdevreg opnb-a-reg key-on #x28 :place (aref *opnb-regs-a* #x28)
  :write ((let ((ch (case (logand v 7) (1 0) (2 1) (5 2) (6 3) (t 255))))
            (declare (type u8 ch))
            (when (< ch 4)
              (opnb-fm-key ch (ash v -4))))))
(define-opnb-voice-registers opnb-a-reg *opnb-regs-a* 0)
(define-device-access opnb-a-reg)

;; bank B: ADPCM-A's six channels and the FM channels 2, 3
(defdevice opnb-b-reg :size #x100 :width 8 :rest-write ((setf (aref *opnb-regs-b* off) v)))
(defdevreg opnb-b-reg adpcma-keys #x00 :place (aref *opnb-regs-b* #x00)
  ;; bit 7: the channels named in bits 5..0 stop, else they start
  :write ((dotimes (ch 6)
            (when (logbitp ch v)
              (if (/= (logand v #x80) 0)
                  (setf (aref *opnb-aa-on* ch) 0)
                  (let ((st (ash (logior (devreg opnb-b-reg start-low ch) (ash (devreg opnb-b-reg start-high ch) 8)) 8))
                        (en (logior (ash (logior (devreg opnb-b-reg end-low ch) (ash (devreg opnb-b-reg end-high ch) 8)) 8) #xFF)))
                    (declare (type u32 st en))
                    (setf (aref *opnb-aa-on* ch) 1
                          (aref *opnb-aa-pos* ch) st
                          (aref *opnb-aa-end* ch) en
                          (aref *opnb-aa-step* ch) 0
                          (aref *opnb-aa-nib* ch) 0
                          (aref *opnb-aa-acc* ch) 0)))))))
(defdevreg opnb-b-reg adpcma-total #x01 :place (aref *opnb-regs-b* #x01) :write ((setq *opnb-aa-tl* (logand v #x3F))))
(defdevreg opnb-b-reg pan-volume (#x08 :count 6) :place (aref *opnb-regs-b* (+ #x08 i))
  :write ((setf (aref *opnb-aa-pan* i) (ash v -6)
                (aref *opnb-aa-vol* i) (logand v #x1F))))
(defdevreg opnb-b-reg start-low  (#x10 :count 6) :place (aref *opnb-regs-b* (+ #x10 i)))
(defdevreg opnb-b-reg start-high (#x18 :count 6) :place (aref *opnb-regs-b* (+ #x18 i)))
(defdevreg opnb-b-reg end-low    (#x20 :count 6) :place (aref *opnb-regs-b* (+ #x20 i)))
(defdevreg opnb-b-reg end-high   (#x28 :count 6) :place (aref *opnb-regs-b* (+ #x28 i)))
(define-opnb-voice-registers opnb-b-reg *opnb-regs-b* 2)
(define-device-access opnb-b-reg)

;; the four ports: an index and its data for each bank; a read gives a status, or the SSG's register
(defdevice opnb-port :size 4 :width 8)
(defdevreg opnb-port address-a 0 :access :wo :place *opnb-addr-a* :write ((when (< v #x10) (ay-write-addr v))))
(defdevreg opnb-port status-0  0 :access :ro :place *opnb-status0*)
(defdevreg opnb-port data-a    1 :keep 0 :read (if (< *opnb-addr-a* #x10) (ay-read-data) #xFF)
  :write ((opnb-a-reg-write *opnb-addr-a* v)))
(defdevreg opnb-port address-b 2 :access :wo :place *opnb-addr-b*)
(defdevreg opnb-port status-1  2 :access :ro :place *opnb-status1*)
(defdevreg opnb-port data-b    3 :access :wo :keep 0 :write ((opnb-b-reg-write *opnb-addr-b* v)))
(defdevreg opnb-port status-1-b 3 :access :ro :place *opnb-status1*)
(define-device-access opnb-port)

(defun ym2610-write (port val)
  "write VAL to YM2610 port 0..3"
  (declare (type u8 port val))
  (setq *opnb-writes* (wrap 64 (+ *opnb-writes* 1)))
  (opnb-port-write port val)
  nil)

;;; ---- the voices -------------------------------------------------------------------------------------------------

(defvoice opnb-clocks ()                ; the timers each step, the envelopes every third
  (:do (setq *opnb-status0* (fm-timers-step *opnb-timers*)))
  (:every 3 :up *opnb-eg-div*)
  (:set *opnb-eg-cnt* (logand (+ *opnb-eg-cnt* 1) #xFFFF))
  (:do (opnb-fm-envelopes)))

(defvoice opnb-channel (ch 4)
  (:fm out (opnb-fm ch))
  (:wave out (if (logbitp 7 (opnb-ch-reg ch #xB4)) 1 0) (if (logbitp 6 (opnb-ch-reg ch #xB4)) 1 0)))

;; the SSG steps once in 32 of the chip's clocks and a sample is 144: 9 steps in 2 samples ([MAME]
;; 3rdparty/ymfm/src/ymfm_opn.cpp:1795). The sample reads the level that the last step left: it is a level held, as
;; every AY in the tree is read
(defvoice opnb-ssg-clock ()
  (:every 2 :by 9 *opnb-ssg-halves*)
  (:do (ay-step)))

(defvoice opnb-aa-clock ()              ; ADPCM-A goes at a third of the FM's rate, and is heard in that step alone
  (:every 3 :up *opnb-aa-div*)
  (:pulse opnb-aa))

(defvoice opnb-adpcma (ch 6)            ; two samples a byte, the high half first
  (:while (and (logbitp 0 opnb-aa) (= (aref *opnb-aa-on* ch) 1)) :silent)
  (:let (b u8 (ym2610-adpcma-read (aref *opnb-aa-pos* ch))))
  (:sample (aref *opnb-aa-acc* ch) (opnb-adpcma-decode ch (if (= (aref *opnb-aa-nib* ch) 0) (ash b -4) (logand b #x0F))))
  (:branch (:toggle (aref *opnb-aa-nib* ch) :falling)
           (:set (aref *opnb-aa-pos* ch) (+ (aref *opnb-aa-pos* ch) 1))
           (:while (> (aref *opnb-aa-pos* ch) (aref *opnb-aa-end* ch)))
           (:set (aref *opnb-aa-on* ch) 0)
           (:do (opnb-end-flag (ash 1 ch))))
  (:wave (aref *opnb-aa-acc* ch)        ; nothing from the channel that ended at this step
         (if (and (= (aref *opnb-aa-on* ch) 1) (logbitp 1 (aref *opnb-aa-pan* ch))) (+ (aref *opnb-aa-vol* ch) 1) 0)
         (if (and (= (aref *opnb-aa-on* ch) 1) (logbitp 0 (aref *opnb-aa-pan* ch))) (+ (aref *opnb-aa-vol* ch) 1) 0)
         :shift -4))

(defvoice opnb-adpcmb ()
  (:while (= *opnb-ab-on* 1) :silent)
  (:sample *opnb-ab-acc* (opnb-adpcmb-decode))
  (:wave *opnb-ab-acc* (if (logbitp 1 *opnb-ab-pan*) *opnb-ab-vol* 0) (if (logbitp 0 *opnb-ab-pan*) *opnb-ab-vol* 0)
         :shift -10))

;; one FM sample a step (~55555 Hz at 8 MHz), left and right: the FM's and both ADPCMs' sum, held within 16 bits
;; ([MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:2188-2191). The SSG is an output of its own, which each board weighs
(defun ym2610-step ()
  "one sample"
  (let ((l 0) (r 0))
    (declare (type s32 l r))
    (voices-sound (opnb-clocks opnb-ssg-clock opnb-channel opnb-aa-clock opnb-adpcma opnb-adpcmb) l r)
    (setq *opnb-out-l* (max -32768 (min 32767 l)) *opnb-out-r* (max -32768 (min 32767 r))))
  nil)

(defun ym2610-sample-l () *opnb-out-l*)
(defun ym2610-sample-r () *opnb-out-r*)
;; the SSG's three channels summed, times 2/3 of the source's amplitudes, up to 32760 against its 32764 ([MAME]
;; 3rdparty/ymfm/src/ymfm_opn.cpp:488-500): the AY's levels are a quarter of that
(defun ym2610-ssg () (ash (ay-sample) 2))

(defsoundchip ym2610 :divider 144 :reset (ym2610-reset) :step (ym2610-step)
  :out ((ym2610-sample-l) (ym2610-sample-r)))
