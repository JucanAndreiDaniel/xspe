;;;; gf1.lisp - the Gravis UltraSound (GF1): its ports, voice and global registers, DRAM, DMA, timers and IRQs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The classic GUS ([GUS-SDK] revision 2.22: ULTRAWRD.DOC, GF1HWARE.H; what
;;;; a program sees otherwise as [86BOX] snd_gus.c has it): a GF1 of 32 voices over up to
;;;; 1 MiB of DRAM, its voices core/audio/audwt.lisp's bank (the GF1's 20.9
;;;; addresses its positions times 2^7, its 12-bit log volume the bank's
;;;; +WT-LOG12+ scale, its 16-bit addressing the bank's GF1-16 mode). Its
;;;; ports from the base 2x0h:
;;;;
;;;;   2x0h  the mix control (bit 6 selects what 2xBh writes: IRQ or DMA)
;;;;   2x6h  the IRQ status: bit 2/3 timer 1/2, 5 a voice's wave, 6 a voice's
;;;;         volume ramp, 7 the DMA's terminal count (when 41h bit 5 asks)
;;;;   2x8h  the AdLib-like timer status (read), its index (write); 2x9h data
;;;;   2xBh  the IRQ or the DMA channel latch: the card moves to it
;;;;   3x0h 3x1h  the MIDI UART's status and data: out only, counted
;;;;   3x2h  the voice a voice register reaches; 3x3h the register (00h-0Eh
;;;;         written, 80h-8Fh read; 41h-4Ch the global ones)
;;;;   3x4h 3x5h  the register's low and high byte (an 8-bit one at 3x5h)
;;;;   3x7h  the DRAM byte at 43h/44h's address
;;;;
;;;; The voice registers: 00h its control (bit 0/1 stopped/stop, 2 16-bit, 3
;;;; loop, 4 bidirectional, 5 IRQ at the end, 6 backward, 7 its IRQ pending),
;;;; 01h the frequency control (bits 15:1, 6.9: the step a frame), 02h-05h the
;;;; start and end (20.4), 06h the ramp's rate (bits 5:0 the increment of the
;;;; 12-bit volume, bits 7:6 every 1, 8, 64, 512 frames), 07h 08h the ramp's
;;;; start and end (the volume's top 8 bits), 09h the volume (bits 15:4),
;;;; 0Ah 0Bh the position (20.9), 0Ch the pan (0 left, 15 right: the equal
;;;; power law AUD-PAN-GAIN at 128 x p / 15, floored *unverified*), 0Dh the
;;;; ramp's control (as 00h; bit 2 the rollover: refused once), 0Eh the
;;;; voices that run (14-32: the output rate is 617400 / N Hz floored, 44100
;;;; at 14, [86BOX]'s gusfreqs), 8Fh the IRQ source (the lowest voice with an
;;;; IRQ: bit 7 clear its wave's, bit 6 clear its ramp's, bit 5 always set
;;;; ([GUS-SDK] 2.6.2: 60h|v, A0h|v, 20h|v both, E0h none); the read clears it).
;;;; The ramp's increment is added to the 12-bit volume every 1, 8, 64, 512
;;;; frames ([GUS-SDK] 2.22); the hardware's overshoot past a limit with a
;;;; large step (which the SDK avoids by its 64-4032 limits) is not described:
;;;; the ramp stops at its end.
;;;; The global ones: 41h the DMA's control (bit 0 go, 1 DRAM to the host, 2
;;;; the 16-bit channel's addressing, 5 its IRQ, 6 read: the IRQ pending, 7
;;;; the sample's sign bit flipped), 42h its DRAM address / 16, 43h 44h the
;;;; DRAM's peek address, 45h the timers' IRQ enables (bits 2, 3), 46h 47h
;;;; timer 1 (80 us a count) and 2 (320 us) from their value to 100h, 4Ch the
;;;; reset (bit 0 run, 1 the DAC, 2 the IRQs).
;;;;
;;;; Between two samples by [86BOX]'s rule: linear by the 9-bit fraction when
;;;; the step is below one sample, else the sample at the position (the
;;;; bank's interp 2). A DMA transfer runs at once when 41h starts it, as in
;;;; [86BOX] (the GF1's DMA rate, 41h bits 4:3, is kept, not timed).

(in-package :dev.audio.gus)

(defmacro garr (type n init) `(make-array ,n :element-type ',type :initial-element ,init))

(defstruct (gus (:conc-name gus-))
  (card (make-isa-card) :type isa-card)
  (wt (make-aud-wt :gf1-16 1 :interp 2) :type aud-wt)
  (src (make-aud-src) :type aud-src)
  (ram-size #x100000 :type u32)
  (voice 0 :type u32) (global 0 :type u32) (mixctl 0 :type u32) (adidx 0 :type u32) (ad-status 0 :type u32)
  (rst 0 :type u32) (dmactrl 0 :type u32) (dmaaddr 0 :type u32) (peek 0 :type u32) (tctrl 0 :type u32)
  ;; the two timers: the count, the value it starts from again, 1 while it runs
  (t-count (garr u32 2 0) :type (simple-array u32 (2)))
  (t-load (garr u32 2 0) :type (simple-array u32 (2)))
  (t-on (garr u32 2 0) :type (simple-array u32 (2)))
  (irqstatus 0 :type u32) (dmaover 0 :type u32)
  (raw (garr u32 512 0) :type (simple-array u32 (512)))    ; voice x 16 + register: the values written
  (pan (garr u8 32 7) :type (simple-array u8 (32)))
  (rate 44100 :type u32) (voices 14 :type u32)
  (hz 1 :type u64) (fbase 0 :type u64) (fdone 0 :type u64) (tbase 0 :type u64) (t80 0 :type u64) (t320 0 :type u64)
  (midi 0 :type u64)
  (refused 0 :type u64))

(defun gus-refuse (g bit)
  (declare (type gus g) (type u32 bit))
  (unless (logbitp bit (gus-refused g))
    (setf (gus-refused g) (logior (gus-refused g) (ash 1 bit)))
    (case bit
      (0 (say 0 "gus: a voice's rollover (0Dh bit 2) is not described: the voice stops at its end"))
      (1 (say 1 "gus: MIDI out has no synthesizer yet: its bytes are counted"))
      (2 (say 0 "gus: a DMA transfer from DRAM to the host (41h bit 1) is not described: refused"))
      (t (say 0 "gus: the GF1's sampling (48h, 49h) is not described: there is no input"))))
  nil)

;;; ---- voices -------------------------------------------------------------------------------------------------

(defun v-addr (hi lo)
  "a 20.x address of two registers as the bank's position: HI bits 12:0 the address's 19:7, LO bits 15:9 its 6:0,
   LO bits 8:0 the 9-bit fraction"
  (declare (type u32 hi lo))
  (ash (logior (ash (logior (ash (logand hi #x1FFF) 7) (ash lo -9)) 9) (logand lo #x1FF)) 7))

(defun v-set-pan (g v)
  (declare (type gus g) (type u32 v))
  (let ((p (floor (* 128 (aref (gus-pan g) v)) 15)) (w (gus-wt g)))
    (declare (type u32 p))
    (setf (aref (aud-wt-gl w) v) (aud-pan-gain p 0) (aref (aud-wt-gr w) v) (aud-pan-gain p 1)))
  nil)

(defun v-ctrl-mode (c)
  "the bank's mode bits of the voice control C (00h)"
  (declare (type u32 c))
  (logior (if (= (logand c 3) 0) +wt-on+ 0) (if (logbitp 2 c) +wt-16bit+ 0) (if (logbitp 3 c) +wt-loop+ 0)
          (if (logbitp 4 c) +wt-bidi+ 0) (if (logbitp 5 c) +wt-irq+ 0) (if (logbitp 6 c) +wt-back+ 0)))

(defun v-rctrl-mode (c)
  (declare (type u32 c))
  (logior (if (= (logand c 3) 0) +wtr-on+ 0) (if (logbitp 3 c) +wtr-loop+ 0) (if (logbitp 4 c) +wtr-bidi+ 0)
          (if (logbitp 5 c) +wtr-irq+ 0) (if (logbitp 6 c) +wtr-back+ 0)))

(defmacro selected (g) "the voice that a voice register reaches" `(logand (gus-voice ,g) 31))
(defmacro raw (g reg) "what was written to the selected voice's register REG" `(aref (gus-raw ,g) (+ (* (selected ,g) 16) ,reg)))
(defmacro of-voice (array g) "the selected voice's element of the bank's ARRAY" `(aref (,array (gus-wt ,g)) (selected ,g)))
(defmacro irq-off (irqs g) `(setf (,irqs (gus-wt ,g)) (logand (,irqs (gus-wt ,g)) (lognot (ash 1 (selected ,g))))))

(defun v-set-step (g)
  (declare (type gus g))
  (setf (of-voice aud-wt-step g) (ash (ash (raw g 1) -1) 7))
  nil)
(defun v-set-start (g)
  (declare (type gus g))
  (setf (of-voice aud-wt-start g) (v-addr (raw g 2) (logand (raw g 3) #xFFE0)))
  nil)
(defun v-set-end (g)
  (declare (type gus g))
  (setf (of-voice aud-wt-end g) (v-addr (raw g 4) (logand (raw g 5) #xFFE0)))
  nil)
(defun v-set-vol (g)
  (declare (type gus g))
  (setf (of-voice aud-wt-vol g) (ash (raw g 9) -4))
  nil)
(defun v-set-pos (g)
  (declare (type gus g))
  (setf (of-voice aud-wt-pos g) (v-addr (raw g 10) (raw g 11)))
  nil)

(defun voices-set (g n)
  "0Eh: N + 1 voices run, 14 to 32, and set the output's rate"
  (declare (type gus g) (type u32 n))
  (let ((k (max 14 (min 32 (+ n 1)))))
    (declare (type u32 k))
    (setf (gus-voices g) k (aud-wt-voices (gus-wt g)) k)
    (gus-set-rate g (floor 617400 k)))
  nil)

(defun irq-source (g)
  "the 8Fh value: the lowest voice with a wave or ramp IRQ, bit 7 clear for its wave's, bit 6 for its ramp's
   ([GUS-SDK] 2.6.2; [86BOX] sets bit 7 when both are pending), E0h for none"
  (declare (type gus g))
  (let ((w (gus-wt g)))
    (dotimes (c 32 #xE0)
      (let ((wv (ldb (byte 1 c) (aud-wt-irq-wave w))) (rv (ldb (byte 1 c) (aud-wt-irq-vol w))))
        (declare (type u32 wv rv))
        (when (or (= wv 1) (= rv 1))
          (return (logior #x20 c (if (= wv 1) 0 #x80) (if (= rv 1) 0 #x40))))))))

(defun v-control (g)
  "80h: 00h's bits 2-6 as written, whether the voice stands (0), goes backward (6) and has its IRQ pending (7)"
  (declare (type gus g))
  (let ((m (of-voice aud-wt-mode g)))
    (declare (type u32 m))
    (logior (logand (raw g 0) #x7C) (if (= (logand m +wt-on+) 0) 1 0) (if (= (logand m +wt-back+) 0) 0 #x40)
            (if (logbitp (selected g) (aud-wt-irq-wave (gus-wt g))) #x80 0))))

(defun v-ramp-control (g)
  "8Dh: the same of the volume ramp"
  (declare (type gus g))
  (let ((m (of-voice aud-wt-vmode g)))
    (declare (type u32 m))
    (logior (logand (raw g 13) #x3C) (if (= (logand m +wtr-on+) 0) 1 0) (if (= (logand m +wtr-back+) 0) 0 #x40)
            (if (logbitp (selected g) (aud-wt-irq-vol (gus-wt g))) #x80 0))))

(defun v-pos-lo (g)
  "8Bh: the position's low register"
  (declare (type gus g))
  (let ((a (ash (of-voice aud-wt-pos g) -7)))
    (declare (type u64 a))
    (logior (ash (logand (ash a -9) #x7F) 9) (logand a #x1FF))))

(defun irq-source-take (g)
  "8Fh: the lowest voice with an IRQ, whose IRQs the read clears"
  (declare (type gus g))
  (let ((s (irq-source g)) (w (gus-wt g)))
    (declare (type u32 s))
    (unless (= s #xE0)
      (let ((c (logand s 31)))
        (setf (aud-wt-irq-wave w) (logand (aud-wt-irq-wave w) (lognot (ash 1 c)))
              (aud-wt-irq-vol w) (logand (aud-wt-irq-vol w) (lognot (ash 1 c))))))
    s))

;;; ---- time ---------------------------------------------------------------------------------------------------

(defun gus-set-rate (g rate)
  "the output's rate (the voices' count changed): the frames counted from the last one made"
  (declare (type gus g) (type u32 rate))
  (unless (= rate (gus-rate g))
    (let ((now (+ (gus-fbase g) (floor (* (gus-fdone g) (gus-hz g)) (gus-rate g)))))
      (declare (type u64 now))
      (setf (gus-fbase g) now (gus-fdone g) 0 (gus-rate g) rate (aud-wt-rate (gus-wt g)) rate)
      (aud-src-rate (gus-src g) rate)))
  nil)

;;; timer 1 (K 0, a count each 80 us) and timer 2 (K 1, each 320 us): up from their value, at 100h again from it, their
;;; bit of 2x8h (6, 5) and, when 45h bit 2 or 3 asks, their IRQ (2x8h bit 2 or 1, 2x6h bit 2 or 3)
(defvoice gus-timer (k 2)
  (:branch (:while (= (aref (gus-t-on g) k) 1))
           (:set (aref (gus-t-count g) k) (+ (aref (gus-t-count g) k) 1))
           (:branch (:while (> (aref (gus-t-count g) k) #xFF))
                    (:set (aref (gus-t-count g) k) (aref (gus-t-load g) k))
                    (:set (gus-ad-status g) (logior (gus-ad-status g) (if (= k 0) #x40 #x20)))
                    (:branch (:while (logbitp (+ 2 k) (gus-tctrl g)))
                             (:set (gus-ad-status g) (logior (gus-ad-status g) (if (= k 0) 4 2)))
                             (:set (gus-irqstatus g) (logior (gus-irqstatus g) (ash 4 k)))))))

(defvoices gus-tick80 ((gus-timer 0)) :args ((g gus)))
(defvoices gus-tick320 ((gus-timer 1)) :args ((g gus)))

(defun gus-catch-up (g now)
  "the voices' frames and the timers' counts up to the machine's time NOW"
  (declare (type gus g) (type u64 now))
  (when (> now (gus-fbase g))
    (let ((due (floor (* (- now (gus-fbase g)) (gus-rate g)) (gus-hz g))) (run (= (logand (gus-rst g) 3) 3)))
      (declare (type u64 due))
      (loop while (< (gus-fdone g) due) do
        (let ((f (if run (aud-wt-frame (gus-wt g)) 0)))
          (declare (type u32 f))
          (aud-src-frame (gus-src g) (sext 16 (logand f #xFFFF)) (sext 16 (ash f -16))))
        (setf (gus-fdone g) (+ (gus-fdone g) 1)))))
  (when (> now (gus-tbase g))
    (let ((d80 (floor (* (- now (gus-tbase g)) 12500) (gus-hz g)))
          (d320 (floor (* (- now (gus-tbase g)) 3125) (gus-hz g))))
      (declare (type u64 d80 d320))
      (loop while (< (gus-t80 g) d80) do (gus-tick80 g) (setf (gus-t80 g) (+ (gus-t80 g) 1)))
      (loop while (< (gus-t320 g) d320) do (gus-tick320 g) (setf (gus-t320 g) (+ (gus-t320 g) 1)))))
  nil)

(defun gus-line (g)
  "the card's IRQ line"
  (declare (type gus g))
  (let ((w (gus-wt g)) (s (gus-irqstatus g)))
    (declare (type u32 s))
    (if (or (/= (aud-wt-irq-wave w) 0) (/= (aud-wt-irq-vol w) 0)
            (and (logbitp 2 (gus-tctrl g)) (logbitp 2 s)) (and (logbitp 3 (gus-tctrl g)) (logbitp 3 s))
            (and (logbitp 7 s) (logbitp 5 (gus-dmactrl g))))
        1 0)))

(defun gus-next (g now)
  "the machine's time units from NOW to the next 80 us count of a running timer, or to the next frame when a voice
   asks for an IRQ (#xFFFFFFFFFFFFFFFF: none)"
  (declare (type gus g) (type u64 now))
  (let ((n #xFFFFFFFFFFFFFFFF) (w (gus-wt g)))
    (declare (type u64 n))
    (when (or (= (aref (gus-t-on g) 0) 1) (= (aref (gus-t-on g) 1) 1))
      (let ((at (+ (gus-tbase g) (ceiling (* (+ (gus-t80 g) 1) (gus-hz g)) 12500))))
        (declare (type u64 at))
        (setq n (if (> at now) (- at now) 1))))
    (dotimes (v (gus-voices g))
      (when (or (and (/= (logand (aref (aud-wt-mode w) v) +wt-on+) 0) (/= (logand (aref (aud-wt-mode w) v) +wt-irq+) 0))
                (and (/= (logand (aref (aud-wt-vmode w) v) +wtr-on+) 0) (/= (logand (aref (aud-wt-vmode w) v) +wtr-irq+) 0)))
        ;; a voice that may end: its time a frame at a time (the frames to its end are not worked out)
        (let ((at (+ (gus-fbase g) (ceiling (* (+ (gus-fdone g) 1) (gus-hz g)) (gus-rate g)))))
          (declare (type u64 at))
          (setq n (min n (if (> at now) (- at now) 1))))
        (return)))
    n))

;;; ---- DMA ------------------------------------------------------------------------------------------------------

(defun dma-go (g dma val)
  "41h written with bit 0: the transfer from the host into DRAM, to the channel's terminal count"
  (declare (type gus g) (type isadma dma) (type u32 val))
  (if (logbitp 1 val)
      (gus-refuse g 2)
      (let ((ch (isa-card-dma (gus-card g))) (mem (aud-wt-mem (gus-wt g))))
        (declare (type u32 ch))
        (dotimes (k 65536)
          (let ((d (isadma-read dma ch)))
            (declare (type u32 d))
            (when (= d +isadma-none+) (return))
            (if (logbitp 2 val)
                (let ((a (logior (logand (gus-dmaaddr g) #xC0000) (logand (ash (gus-dmaaddr g) 1) #x3FFFE)))
                      (x (logxor (logand d #xFFFF) (if (logbitp 7 val) #x8080 0))))
                  (declare (type u32 a x))
                  (when (< a (gus-ram-size g)) (setf (aref mem a) (logand x #xFF)))
                  (when (< (+ a 1) (gus-ram-size g)) (setf (aref mem (+ a 1)) (ash x -8))))
                (when (< (gus-dmaaddr g) (gus-ram-size g))
                  (setf (aref mem (gus-dmaaddr g)) (logxor (logand d #xFF) (if (logbitp 7 val) #x80 0)))))
            (setf (gus-dmaaddr g) (logand (+ (gus-dmaaddr g) 1) #xFFFFF))
            (when (/= (logand d +isadma-tc+) 0) (return))))
        (setf (gus-dmactrl g) (logand val (lognot #x40)) (gus-irqstatus g) (logior (gus-irqstatus g) #x80))))
  nil)

;;; ---- the registers behind 3x3h ---------------------------------------------------------------------------

(defun reset-write (g v)
  "4Ch; bit 0 clear, the master reset: the voices stopped, the IRQs cleared"
  (declare (type gus g) (type u32 v))
  (when (= (logand v 1) 0)
    (let ((w (gus-wt g)))
      (dotimes (k 32) (setf (aref (aud-wt-mode w) k) 0 (aref (aud-wt-vmode w) k) 0))
      (setf (aud-wt-irq-wave w) 0 (aud-wt-irq-vol w) 0 (gus-irqstatus g) 0)))
  nil)

(defun dma-control-take (g)
  "41h read: bit 6 says that the DMA's IRQ is pending, and the read clears it"
  (declare (type gus g))
  (let ((v (logior (gus-dmactrl g) (if (logbitp 7 (gus-irqstatus g)) #x40 0))))
    (declare (type u32 v))
    (setf (gus-irqstatus g) (logand (gus-irqstatus g) (lognot #x80)))
    v))

;; register R's low byte (3x4h) at 2R, its high byte (3x5h) at 2R + 1. An 8-bit register is written at 3x5h, and one of a voice
;; reads the same at both. 00h-0Eh write the selected voice's, 80h-8Fh read them
(defdevice gf1 :size #x200 :width 8 :state (gus g :declared t) :with ((dma isadma)) :rest #xFF)
(defdevreg gf1 control #x001 :access :wo :place (raw g 0)
  :write ((setf (of-voice aud-wt-mode g) (v-ctrl-mode v)) (unless (logbitp 5 v) (irq-off aud-wt-irq-wave g))))
(defdevreg gf1 frequency-low #x002 :access :wo :place (ldb (byte 8 0) (raw g 1)) :write ((v-set-step g)))
(defdevreg gf1 frequency-high #x003 :access :wo :place (ldb (byte 8 8) (raw g 1)) :write ((v-set-step g)))
(defdevreg gf1 start-low (#x004 :count 2 :stride 2) :access :wo :place (ldb (byte 8 0) (raw g (+ 2 i))) :write ((v-set-start g)))
(defdevreg gf1 start-high (#x005 :count 2 :stride 2) :access :wo :place (ldb (byte 8 8) (raw g (+ 2 i))) :write ((v-set-start g)))
(defdevreg gf1 end-low (#x008 :count 2 :stride 2) :access :wo :place (ldb (byte 8 0) (raw g (+ 4 i))) :write ((v-set-end g)))
(defdevreg gf1 end-high (#x009 :count 2 :stride 2) :access :wo :place (ldb (byte 8 8) (raw g (+ 4 i))) :write ((v-set-end g)))
(defdevreg gf1 ramp-rate #x00D :access :wo :place (raw g 6)
  :write ((setf (of-voice aud-wt-vinc g) (ldb (byte 6 0) v) (of-voice aud-wt-vperiod g) (ash 1 (* 3 (ldb (byte 2 6) v))))))
(defdevreg gf1 ramp-start #x00F :access :wo :place (raw g 7) :write ((setf (of-voice aud-wt-vstart g) (ash v 4))))
(defdevreg gf1 ramp-end #x011 :access :wo :place (raw g 8) :write ((setf (of-voice aud-wt-vend g) (ash v 4))))
(defdevreg gf1 volume-low #x012 :access :wo :place (ldb (byte 8 0) (raw g 9)) :write ((v-set-vol g)))
(defdevreg gf1 volume-high #x013 :access :wo :place (ldb (byte 8 8) (raw g 9)) :write ((v-set-vol g)))
(defdevreg gf1 position-low (#x014 :count 2 :stride 2) :access :wo :place (ldb (byte 8 0) (raw g (+ 10 i)))
  :write ((v-set-pos g)))
(defdevreg gf1 position-high (#x015 :count 2 :stride 2) :access :wo :place (ldb (byte 8 8) (raw g (+ 10 i)))
  :write ((v-set-pos g)))
(defdevreg gf1 pan #x019 :access :wo :place (raw g 12)
  :write ((setf (aref (gus-pan g) (selected g)) (logand v 15)) (v-set-pan g (selected g))))
(defdevreg gf1 ramp-control #x01B :access :wo :place (raw g 13)
  :write ((setf (of-voice aud-wt-vmode g) (v-rctrl-mode v))
          (when (logbitp 2 v) (gus-refuse g 0))
          (unless (logbitp 5 v) (irq-off aud-wt-irq-vol g))))
(defdevreg gf1 active-voices #x01D :access :wo :place (raw g 14) :write ((voices-set g (logand v 63))))
(defdevreg gf1 register-0f #x01F :access :wo :place (raw g 15))
;; the global ones
(defdevreg gf1 dma-control #x083 :access :wo :keep 0
  :write ((if (logbitp 0 v) (dma-go g dma v) (setf (gus-dmactrl g) (logand v (lognot #x40))))))
(defdevreg gf1 dma-control-read #x083 :access :ro :read (dma-control-take g) :read-acts t)
(defdevreg gf1 dma-address-low #x084 :access :wo :place (ldb (byte 8 4) (gus-dmaaddr g))
  :write ((setf (gus-dmaaddr g) (logand (gus-dmaaddr g) #xFFFF0))))
(defdevreg gf1 dma-address-high #x085 :access :wo :place (ldb (byte 8 12) (gus-dmaaddr g))
  :write ((setf (gus-dmaaddr g) (logand (gus-dmaaddr g) #xFFFF0))))
(defdevreg gf1 dram-address-low #x086 :access :wo :place (ldb (byte 8 0) (gus-peek g)))
(defdevreg gf1 dram-address-middle #x087 :access :wo :place (ldb (byte 8 8) (gus-peek g)))
(defdevreg gf1 dram-address-high #x089 :access :wo :place (ldb (byte 4 16) (gus-peek g)))
(defdevreg gf1 timer-control #x08B :place (gus-tctrl g)
  :write ((setf (gus-irqstatus g) (logand (gus-irqstatus g) (logior (lognot #x0C) (logand v #x0C))))))
(defdevreg gf1 timer (#x08D :count 2 :stride 2) :access :wo :place (aref (gus-t-load g) i)
  :write ((setf (aref (gus-t-count g) i) v (aref (gus-t-on g) i) 1)))
(defdevreg gf1 sampling (#x091 :count 2 :stride 2) :access :wo :keep 0 :write ((gus-refuse g 3)))
(defdevreg gf1 reset #x099 :place (gus-rst g) :keep #x07 :write ((reset-write g v)))
;; the selected voice's, read
(defdevreg gf1 control-read (#x100 :count 2) :access :ro :read (v-control g))
(defdevreg gf1 written-low (#x102 :count 5 :stride 2) :access :ro :read (ldb (byte 8 0) (raw g (+ 1 i))))
(defdevreg gf1 written-high (#x103 :count 5 :stride 2) :access :ro :read (ldb (byte 8 8) (raw g (+ 1 i))))
(defdevreg gf1 ramp-read (#x10C :count 6) :access :ro :read (ldb (byte 8 0) (raw g (+ 6 (ash i -1)))))
(defdevreg gf1 volume-read (#x112 :count 2) :access :ro :read (logand (ash (of-voice aud-wt-vol g) (- 4 (* 8 i))) #xFF))
(defdevreg gf1 position-read-high (#x114 :count 2) :access :ro
  :read (logand (ash (logand (ash (of-voice aud-wt-pos g) -23) #x1FFF) (* -8 i)) #xFF))
(defdevreg gf1 position-read-low (#x116 :count 2) :access :ro :read (logand (ash (v-pos-lo g) (* -8 i)) #xFF))
(defdevreg gf1 pan-read (#x118 :count 2) :access :ro :read (ldb (byte 8 0) (raw g 12)))
(defdevreg gf1 ramp-control-read (#x11A :count 2) :access :ro :read (v-ramp-control g))
(defdevreg gf1 active-voices-read (#x11C :count 2) :access :ro :read (logior #xC0 (- (gus-voices g) 1)))
(defdevreg gf1 irq-source (#x11E :count 2) :access :ro :read (irq-source-take g) :read-acts t)
(define-device-access gf1 :read gf1-reg-read :write gf1-reg-write)

;;; ---- the card ---------------------------------------------------------------------------------------------

(defun gus-reset (g hz out interp ram)
  "the card at power-on: the machine's time counts HZ a second, the output OUT frames by INTERP, RAM bytes of DRAM"
  (declare (type gus g) (type u64 hz) (type u32 out ram) (type u8 interp))
  (setf (gus-hz g) hz (gus-ram-size g) ram (gus-voice g) 0 (gus-global g) 0 (gus-rst g) 0 (gus-dmactrl g) 0
        (gus-tctrl g) 0 (aref (gus-t-on g) 0) 0 (aref (gus-t-on g) 1) 0 (gus-irqstatus g) 0 (gus-ad-status g) 0 (gus-midi g) 0
        (gus-fbase g) 0 (gus-fdone g) 0 (gus-tbase g) 0 (gus-t80 g) 0 (gus-t320 g) 0 (gus-voices g) 14 (gus-rate g) 44100)
  (let ((w (gus-wt g)))
    (setf (aud-wt-voices w) 14 (aud-wt-rate w) 44100 (aud-wt-scale w) +wt-log12+ (aud-wt-irq-wave w) 0
          (aud-wt-irq-vol w) 0)
    (dotimes (v 32)
      (setf (aref (aud-wt-mode w) v) 0 (aref (aud-wt-vmode w) v) 0 (aref (aud-wt-vol w) v) 0 (aref (gus-pan g) v) 7)
      (v-set-pan g v)))
  (dotimes (k 512) (setf (aref (gus-raw g) k) 0))
  (aud-src-set (gus-src g) 44100 out interp)
  nil)

(defun irq-status (g)
  "2x6h; the DMA's terminal count is seen when 41h bit 5 asks"
  (declare (type gus g))
  (let ((s (logior (logand (gus-irqstatus g) #x8C) (if (/= (aud-wt-irq-wave (gus-wt g)) 0) #x20 0)
                   (if (/= (aud-wt-irq-vol (gus-wt g)) 0) #x40 0))))
    (declare (type u32 s))
    (if (logbitp 5 (gus-dmactrl g)) s (logand s #x7F))))

(defun latch-irq (g n)
  "the IRQ latch's channel N; 0 keeps the card's"
  (declare (type gus g) (type u32 n))
  (let ((irq (case n (1 2) (2 5) (3 3) (4 7) (5 11) (6 12) (7 15) (t 0))))
    (declare (type u32 irq))
    (unless (= irq 0) (setf (isa-card-irq (gus-card g)) irq)))
  nil)

(defun latch-dma (g n)
  (declare (type gus g) (type u32 n))
  (let ((ch (case n (1 1) (2 3) (3 5) (4 6) (5 7) (t 0))))
    (declare (type u32 ch))
    (unless (= ch 0) (setf (isa-card-dma (gus-card g)) ch)))
  nil)

(defmacro dram-byte (g) `(aref (aud-wt-mem (gus-wt ,g)) (gus-peek ,g)))

;; the ports, from the card's base: 2x0h-2xFh, 3x0h-3x7h at 100h
(defdevice gus-ports :size #x200 :width 8 :state (gus g :declared t) :with ((dma isadma)) :rest #xFF)
(defdevreg gus-ports mix-control #x000 :access :wo :place (gus-mixctl g))
(defdevreg gus-ports irq-status #x006 :access :ro :read (irq-status g))
(defdevreg gus-ports timer-status #x008 :access :ro :place (gus-ad-status g))
(defdevreg gus-ports timer-index #x008 :access :wo :place (gus-adidx g))
(defdevreg gus-ports timer-data #x009 :access :wo :when (= (gus-adidx g) 4) :keep 0
  :write ((if (logbitp 7 v)
              (setf (gus-ad-status g) 0)
              (setf (aref (gus-t-on g) 0) (ldb (byte 1 0) v) (aref (gus-t-on g) 1) (ldb (byte 1 1) v)))))
(defdevreg gus-ports irq-latch #x00B :access :wo :when (logbitp 6 (gus-mixctl g)) :keep 0 :write ((latch-irq g (logand v 7))))
(defdevreg gus-ports dma-latch #x00B :access :wo :keep 0 :write ((latch-dma g (logand v 7))))
(defdevreg gus-ports midi-status #x100 :access :ro :read 2)                                      ; ready to send
(defdevreg gus-ports midi-data #x101 :keep 0 :read 0 :write ((setf (gus-midi g) (+ (gus-midi g) 1)) (gus-refuse g 1)))
(defdevreg gus-ports voice #x102 :place (gus-voice g) :keep #x1F)
(defdevreg gus-ports register #x103 :place (gus-global g))
(defdevreg gus-ports register-data (#x104 :count 2) :keep 0 :read (gf1-reg-read g dma (+ (* 2 (gus-global g)) i)) :read-acts t
  :write ((gf1-reg-write g dma (+ (* 2 (gus-global g)) i) v)))
(defdevreg gus-ports dram #x107 :when (< (gus-peek g) (gus-ram-size g)) :place (dram-byte g))
(defdevreg gus-ports past-the-dram #x107 :access :ro :read 0)
(define-device-access gus-ports)

(defun gus-read (g dma port now)
  (declare (type gus g) (type isadma dma) (type u32 port) (type u64 now))
  (gus-catch-up g now)
  (gus-ports-read g dma (- port (isa-card-iobase (gus-card g)))))

(defun gus-write (g dma port v now)
  (declare (type gus g) (type isadma dma) (type u32 port v) (type u64 now))
  (gus-catch-up g now)
  (gus-ports-write g dma (- port (isa-card-iobase (gus-card g))) (logand v #xFF)))

(defun gus-take (g side)
  "the card's next output frame's SIDE (0 left, taken; 1 right)"
  (declare (type gus g) (type u32 side))
  (aud-src-take (gus-src g) side))
