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
         (type u16 *opnb-ab-deltan*)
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
        *opnb-eg-div* 0 *opnb-aa-div* 0 *opnb-aa-tl* 0 *opnb-ssg-halves* 0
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

;; this chip's own envelope, moved as DEFFM asks: (STEP EG STATE OP AR D1R D2R D1L RR); a rate is read in its state alone
(defmacro opnb-step-op-eg (egs states op ar d1r d2r d1l rr)
  "one operator's envelope: attack, decay to the sustain level, sustain decay, release"
  `(let* ((i ,op)
          (st (aref ,states i))
          (eg (aref ,egs i)))
     (declare (type u8 i st) (type u16 eg))
     (cond
       ((= st 1)                        ; Attack
        (let* ((ar ,ar)
               (step (if (= ar 0) 0 (max 1 (ash (+ 4 (logand ar 3)) (max 0 (- (ash ar -2) 2)))))))
          (declare (type u8 ar) (type u16 step))
          (if (or (>= ar 30) (<= eg step))
              (setf (aref ,egs i) 0 (aref ,states i) 2)
              (setf (aref ,egs i) (- eg step)))))
       ((= st 2)                        ; Decay 1 -> Sustain Level
        (let* ((dr ,d1r)
               (sl-raw ,d1l)
               (sl (if (= sl-raw 15) 992 (ash sl-raw 5)))
               (step (if (= dr 0) 0 (max 1 (ash 1 (max 0 (- (ash dr -2) 2)))))))
          (declare (type u8 dr sl-raw) (type u16 sl step))
          (let ((neg (+ eg step)))
            (declare (type u16 neg))
            (if (>= neg sl)
                (setf (aref ,egs i) (min 1023 sl) (aref ,states i) 3)
                (setf (aref ,egs i) neg)))))
       ((= st 3)                        ; Sustain Decay (SR)
        (let* ((sr ,d2r)
               (step (if (= sr 0) 0 (max 1 (ash 1 (max 0 (- (ash sr -2) 3)))))))
          (declare (type u8 sr) (type u16 step))
          (when (> step 0)
            (let ((neg (+ eg step)))
              (setf (aref ,egs i) (min 1023 neg))
              (when (>= neg 1023) (setf (aref ,states i) 0))))))
       ((= st 4)                        ; Release
        (let* ((rr ,rr)
               (step (max 1 (ash 1 (max 0 (- (ash rr -1) 1))))))
          (declare (type u8 rr) (type u16 step))
          (let ((neg (+ eg step)))
            (if (>= neg 1023)
                (setf (aref ,egs i) 1023 (aref ,states i) 0)
                (setf (aref ,egs i) neg))))))))

;; key scaling: the key code, shifted by KS (bits 7-6 of 50h), is added to twice a rate; this envelope counts in the
;; rate's 5 bits, so the half step is dropped ([MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:344-350)
(defun opnb-ksr (ch slot)
  "what the note of channel CH adds to twice the rates of operator SLOT"
  (declare (type u8 ch slot))
  (let ((hi (opnb-ch-reg ch #xA4)))
    (declare (type u8 hi))
    (ash (fm-keycode (logior (opnb-ch-reg ch #xA0) (ash (logand hi 7) 8)) (logand (ash hi -3) 7))
         (- (logxor (ash (opnb-op-reg ch slot #x50) -6) 3)))))

(defun opnb-rate (r ksr)
  "the 5-bit rate R scaled by KSR; a rate of 0 stays"
  (declare (type u8 r ksr))
  (if (= r 0) 0 (min 31 (+ r (ash ksr -1)))))

(defun opnb-release (rr ksr)
  "the 4-bit release rate RR (in 5 bits 2 RR + 1) scaled by KSR, back in 4 bits"
  (declare (type u8 rr ksr))
  (ash (min 31 (+ (* rr 2) 1 (ash ksr -1))) -1))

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
  (:envelope *opnb-eg-state* opnb-step-op-eg
             (opnb-rate (logand (opnb-op-reg ch slot #x50) #x1F) (opnb-ksr ch slot))
             (opnb-rate (logand (opnb-op-reg ch slot #x60) #x1F) (opnb-ksr ch slot))
             (opnb-rate (logand (opnb-op-reg ch slot #x70) #x1F) (opnb-ksr ch slot))
             (ash (opnb-op-reg ch slot #x80) -4)
             (opnb-release (logand (opnb-op-reg ch slot #x80) #x0F) (opnb-ksr ch slot))))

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
  (case (logand port 3)
    (0 *opnb-status0*)
    (1 (if (< *opnb-addr-a* #x10) (ay-read-data) #xFF))
    (t *opnb-status1*)))

(defun opnb-write-a (reg val)
  (declare (type u8 reg val))
  (setf (aref *opnb-regs-a* reg) val)
  (cond
    ;; 00h..0Fh: 3-channel SSG via shared dev.audio.ay8910
    ((< reg #x10)
     (ay-write-addr reg)
     (ay-write-data val))
    ;; 10h..1Ch: ADPCM-B (Delta-T)
    ((= reg #x10)
     (when (/= (logand val #x01) 0)
       (setq *opnb-ab-on* 0 *opnb-ab-acc* 0 *opnb-ab-step* 127 *opnb-ab-nib* 0))
     (setq *opnb-ab-rep* (if (/= (logand val #x10) 0) 1 0))
     (when (/= (logand val #x80) 0)
       (setq *opnb-ab-on* 1
             *opnb-ab-pos* *opnb-ab-start*
             *opnb-ab-frac* 0 *opnb-ab-nib* 0
             *opnb-ab-acc* 0 *opnb-ab-step* 127)))
    ((= reg #x11) (setq *opnb-ab-pan* (ash val -6)))
    ((or (= reg #x12) (= reg #x13))
     (setq *opnb-ab-start* (ash (logior (aref *opnb-regs-a* #x12) (ash (aref *opnb-regs-a* #x13) 8)) 8)))
    ((or (= reg #x14) (= reg #x15))
     (setq *opnb-ab-end* (logior (ash (logior (aref *opnb-regs-a* #x14) (ash (aref *opnb-regs-a* #x15) 8)) 8) #xFF)))
    ((or (= reg #x19) (= reg #x1A))
     (setq *opnb-ab-deltan* (logior (aref *opnb-regs-a* #x19) (ash (aref *opnb-regs-a* #x1A) 8))))
    ((= reg #x1B) (setq *opnb-ab-vol* val))
    ((= reg #x1C)
     (setq *opnb-flag-mask* val
           *opnb-status1* (logand *opnb-status1* (logxor #xFF val))))
    ;; 24h..27h: Timer A/B
    ((= reg #x24) (fm-timers-write-ta-hi *opnb-timers* val))
    ((= reg #x25) (fm-timers-write-ta-lo *opnb-timers* val))
    ((= reg #x26) (fm-timers-write-tb *opnb-timers* val))
    ((= reg #x27) (setq *opnb-status0* (fm-timers-write-ctrl *opnb-timers* val)))
    ;; 28h: FM Key-On/Off (bits 2:0 -> 1,2=ch 0,1; 5,6=ch 2,3; bits 7:4 = slots 0..3)
    ((= reg #x28)
     (let* ((raw-ch (logand val 7))
            (ch (case raw-ch (1 0) (2 1) (5 2) (6 3) (t 255))))
       (declare (type u8 raw-ch ch))
       (when (< ch 4)
         (fm-key-slots *opnb-phase* *opnb-eg-state* ch val 4))))
    ;; FM Bank A frequency/multiplier updates
    ((or (and (>= reg #x30) (<= reg #x3F)) (and (>= reg #xA0) (<= reg #xA7)))
     (opnb-update-pinc 0)
     (opnb-update-pinc 1)))
  nil)

(defun opnb-write-b (reg val)
  (declare (type u8 reg val))
  (setf (aref *opnb-regs-b* reg) val)
  (cond
    ;; 00h: ADPCM-A Key On/Off
    ((= reg #x00)
     (let ((key-off (/= (logand val #x80) 0)))
       (dotimes (ch 6)
         (when (logbitp ch val)
           (if key-off
               (setf (aref *opnb-aa-on* ch) 0)
               (let ((st (ash (logior (aref *opnb-regs-b* (+ #x10 ch))
                                      (ash (aref *opnb-regs-b* (+ #x18 ch)) 8)) 8))
                     (en (logior (ash (logior (aref *opnb-regs-b* (+ #x20 ch))
                                              (ash (aref *opnb-regs-b* (+ #x28 ch)) 8)) 8) #xFF)))
                 (declare (type u32 st en))
                 (setf (aref *opnb-aa-on* ch) 1
                       (aref *opnb-aa-pos* ch) st
                       (aref *opnb-aa-end* ch) en
                       (aref *opnb-aa-step* ch) 0
                       (aref *opnb-aa-nib* ch) 0
                       (aref *opnb-aa-acc* ch) 0)))))))
    ((= reg #x01) (setq *opnb-aa-tl* (logand val #x3F)))
    ((and (>= reg #x08) (<= reg #x0D))
     (let ((ch (- reg #x08)))
       (setf (aref *opnb-aa-pan* ch) (ash val -6)
             (aref *opnb-aa-vol* ch) (logand val #x1F))))
    ;; FM Bank B frequency/multiplier updates
    ((or (and (>= reg #x30) (<= reg #x3F)) (and (>= reg #xA0) (<= reg #xA7)))
     (opnb-update-pinc 2)
     (opnb-update-pinc 3)))
  nil)

(defun ym2610-write (port val)
  "write VAL to YM2610 port 0..3"
  (declare (type u8 port val))
  (setq *opnb-writes* (wrap 64 (+ *opnb-writes* 1)))
  (case (logand port 3)
    (0 (setq *opnb-addr-a* val)
       (when (< val #x10) (ay-write-addr val)))
    (1 (opnb-write-a *opnb-addr-a* val))
    (2 (setq *opnb-addr-b* val))
    (t (opnb-write-b *opnb-addr-b* val)))
  nil)

;;; ---- the voices -------------------------------------------------------------------------------------------------

(defvoice opnb-clocks ()                ; the timers each step, the envelopes every third
  (:do (setq *opnb-status0* (fm-timers-step *opnb-timers*)))
  (:every 3 :up *opnb-eg-div*)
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
