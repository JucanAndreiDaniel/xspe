;;;; wifi.lisp - the DS's Wi-Fi hardware as the ARM7 sees it, with nobody in the air.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2016-2026 melonDS team
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; A port of [MELONDS] src/Wifi.cpp's registers, RAM, power, counters and
;;;; transmission, so that a wireless driver starts, scans, hears no one and
;;;; gives up. Not ported: reception, its access point and multiplayer: a frame
;;;; sent goes nowhere and a CMD frame's clients never reply.
;;;;
;;;; 04800000h-0480FFFFh, two times 32 KiB, while POWCNT2 bit 1 is on (else 0,
;;;; writes lost):
;;;;   0000h  the registers
;;;;   1000h  and 6000h: their stored halfwords alone, no effects
;;;;   2000h  FFFFh
;;;;   4000h  8 KiB of RAM
;;;; The bus has 16 bits: a word is two halfwords, the low one first; a byte
;;;; written is lost *(unverified)*.
;;;;
;;;; Time: melonDS steps every 8 microseconds while POWCNT2 bit 1 is on and
;;;; W_POWER_US bit 0 off. Here the counters are worked out from *CYCLES* at
;;;; each access, and one event (+EV-WIFI+) comes at the next of: a 1024th
;;;; microsecond of W_US_COUNT, the pre-beacon, the transceiver's power-up, the
;;;; end of a transmission's phase. All of these stand still with the clock.

(in-package :sys.nds)

(defconstant +irq-wifi+ 24)
(defconstant +wifi-never+ #xFFFFFFFF)    ; no step ahead

(declaim (type u16 *powcnt2* *wifi-waitcnt*))
(defparameter *powcnt2* 0)               ; the ARM7's POWCNT2 (io7.lisp): bit 0 the sound, 1 the Wi-Fi
(defparameter *wifi-waitcnt* 0)          ; WIFIWAITCNT, kept: accesses take no wait states here

(declaim (type (simple-array u16 (2048)) *wifi-regs*) (type (simple-array u16 (4096)) *wifi-ram*)
         (type (simple-array u8 (256)) *wifi-bb*) (type (simple-array u32 (64)) *wifi-rf*)
         (type (simple-array u32 (5)) *wifi-tx-at* *wifi-tx-len* *wifi-tx-phase* *wifi-tx-left*)
         (type (simple-array u8 (5)) *wifi-tx-fast*)
         (type u64 *wifi-stamp* *wifi-count*) (type u32 *wifi-cmd* *wifi-warm*)
         (type u16 *wifi-lfsr* *wifi-clients* *wifi-failed*) (type u8 *wifi-block* *wifi-tx*))
(defparameter *wifi-regs* (make-array 2048 :element-type 'u16 :initial-element 0))
(defparameter *wifi-ram* (make-array 4096 :element-type 'u16 :initial-element 0))
(defparameter *wifi-bb* (make-array 256 :element-type 'u8 :initial-element 0))  ; the baseband chip's registers
(defparameter *wifi-rf* (make-array 64 :element-type 'u32 :initial-element 0))  ; the RF chip's
;; a transmission of each slot, W_TXBUSY's bits: 0, 2, 3 LOC1-3, 1 CMD, 4 the beacon
(defparameter *wifi-tx-at* (make-array 5 :element-type 'u32 :initial-element 0))     ; its header in the RAM
(defparameter *wifi-tx-len* (make-array 5 :element-type 'u32 :initial-element 0))
(defparameter *wifi-tx-fast* (make-array 5 :element-type 'u8 :initial-element 0))    ; 1: 2 Mbit/s
(defparameter *wifi-tx-phase* (make-array 5 :element-type 'u32 :initial-element 0))
(defparameter *wifi-tx-left* (make-array 5 :element-type 'u32 :initial-element 0))   ; of the phase, microseconds
(defparameter *wifi-tx* 255)             ; the slot in the air; 255 none
(defparameter *wifi-stamp* 0)            ; the guest microsecond the counters are at
(defparameter *wifi-count* 0)            ; W_US_COUNT
(defparameter *wifi-cmd* 0)              ; W_CMD_COUNT, microseconds left
(defparameter *wifi-warm* 0)             ; microseconds left of the transceiver's power-up, 0 none
(defparameter *wifi-lfsr* 1)             ; W_RANDOM's 11 bits
(defparameter *wifi-clients* 0)          ; a CMD frame's clients, and those that have not replied
(defparameter *wifi-failed* 0)
(defparameter *wifi-block* 0)            ; 1: the beacon counter raises no interrupt (W_US_COMPARE bit 0)

(defmacro wreg (off) `(aref *wifi-regs* (ash ,off -1)))
(defmacro wram (at) "the RAM's halfword at byte AT" `(aref *wifi-ram* (ash (logand ,at #x1FFE) -1)))

(defun wifi-reset ()
  (dotimes (i 2048) (setf (aref *wifi-regs* i) 0))
  (dotimes (i 4096) (setf (aref *wifi-ram* i) 0))
  (dotimes (i 256) (setf (aref *wifi-bb* i) 0))
  (dotimes (i 64) (setf (aref *wifi-rf* i) 0))
  (dotimes (i 5)
    (setf (aref *wifi-tx-at* i) 0 (aref *wifi-tx-len* i) 0 (aref *wifi-tx-fast* i) 0 (aref *wifi-tx-phase* i) 0
          (aref *wifi-tx-left* i) 0))
  (setf (aref *wifi-bb* #x00) #x6D (aref *wifi-bb* #x5D) #x01 (aref *wifi-bb* #x64) #xFF)
  ;; W_ID by the firmware's console type (1Dh): the DS Lite's and the iQue Lite's C340h, else the DS's
  (let ((type (mem-read 8 (+ +flash-store+ #x1D) :le)))
    (setf (wreg #x000) (if (or (= type #x20) (= type #x63)) #xC340 #x1440)))
  (setf (wreg #x018) #xFFFF (wreg #x01A) #xFFFF (wreg #x01C) #xFFFF
        (wreg #x020) #xFFFF (wreg #x022) #xFFFF (wreg #x024) #xFFFF
        (wreg #x036) 1)                  ; W_POWER_US: the clock off
  (setq *wifi-waitcnt* 0 *wifi-tx* 255 *wifi-stamp* 0 *wifi-count* 0 *wifi-cmd* 0 *wifi-warm* 0 *wifi-lfsr* 1
        *wifi-clients* 0 *wifi-failed* 0 *wifi-block* 0)
  nil)

;;; ---- the interrupts and the transceiver's state -----------------------------------------------------------

(defun wifi-irq-check (before)
  "the ARM7's interrupt 24, as W_IF AND W_IE, BEFORE, leaves 0"
  (declare (type u16 before))
  (when (and (= before 0) (/= (logand (wreg #x010) (wreg #x012)) 0)) (board-irq-raise-cpu 1 +irq-wifi+))
  nil)

(defun wifi-irq (bits)
  "BITS of W_IF set"
  (declare (type u16 bits))
  (let ((before (logand (wreg #x010) (wreg #x012))))
    (setf (wreg #x010) (logior (wreg #x010) bits))
    (wifi-irq-check before))
  nil)

(defun wifi-status (status)
  "W_RF_STATUS, and W_RF_PINS as that status has them"
  (declare (type u16 status))
  (setf (wreg #x214) status
        (wreg #x19C) (case status (0 #x04) ((1 5) #x84) ((3 8) #x46) (6 #x87) (9 #x04) (t 0)))
  nil)

(defun wifi-power (power)
  "melonDS's UpdatePowerStatus: POWER 1 on asked, 2 off asked, 0 neither; W_POWERFORCE and W_MODE_RST bit 0
   override"
  (declare (type u8 power))
  (let* ((state (wreg #x03C))
         (current (logior (if (= (wreg #x034) 1) 1 0) (if (logbitp 9 state) 0 2)))
         (wanted current))
    (declare (type u16 state) (type u32 current wanted))
    (cond ((logbitp 15 (wreg #x040)) (setq wanted (if (logbitp 0 (wreg #x040)) 0 3)))
          ((not (logbitp 0 (wreg #x004))) (setq wanted 0))
          (t (when (= power 0)
               (cond ((= (logand state #x0202) #x0202) (setq power 1))
                     ((= (logand state #x0201) #x0001) (setq power 2))))
             ;; W_POWERDOWNCTRL: bit 0 keeps it on, bit 1 wakes it
             (when (and (= power 2) (logbitp 0 (wreg #x048))) (setq power 0))
             (cond ((= power 1) (setq wanted 3))
                   ((= power 2) (setq wanted (if (= (wreg #x048) 0) 0 3)))
                   ((logbitp 1 (wreg #x048)) (setq wanted 3)))))
    (unless (= wanted current)
      (if (logbitp 0 wanted)
          (unless (logbitp 0 current)
            (setf (wreg #x034) 1)
            (wifi-status 1))
          (progn (setf (wreg #x034) 2)     ; going off: at once with nothing in the air
                 (when (= *wifi-tx* 255) (setf (wreg #x034) 0) (wifi-status 9))))
      (if (logbitp 1 wanted)
          (progn (setf (wreg #x03C) (logior (wreg #x03C) #x0100))
                 (when (and (not (logbitp 1 current)) (= *wifi-warm* 0))
                   (setq *wifi-warm* 2048)
                   (wifi-irq #x0800)))
          (progn (setf (wreg #x03C) (logior (logand (wreg #x03C) #xFEFE) #x0200))
                 (setq *wifi-warm* 0)))))
  nil)

(defun wifi-power-down-mode ()
  "W_POWERDOWNCTRL as W_MODE_WEP's power saving mode forces it while W_POWERTX bit 1 is on"
  (when (logbitp 1 (wreg #x038))
    (case (logand (wreg #x006) 7)
      (1 (setf (wreg #x048) (logior (wreg #x048) 2)))
      (2 (setf (wreg #x048) 3))))
  nil)

;;; ---- the frames sent --------------------------------------------------------------------------------------

(defmacro wifi-slot-reg (slot)
  "the address register of W_TXBUSY's bit SLOT"
  `(case ,slot (0 #x0A0) (1 #x090) (2 #x0A4) (3 #x0A8) (t #x080)))

(defun wifi-preamble (slot)
  (declare (type u32 slot))
  (if (and (= (aref *wifi-tx-fast* slot) 1) (logbitp 2 (wreg #x0BC))) 96 192))

(defun wifi-air-time (slot bytes)
  "BYTES at SLOT's rate, microseconds"
  (declare (type u32 slot bytes))
  (* bytes (if (= (aref *wifi-tx-fast* slot) 1) 4 8)))

(defun wifi-phase (slot phase us)
  (declare (type u32 slot phase us))
  (setf (aref *wifi-tx-phase* slot) phase (aref *wifi-tx-left* slot) (if (= us 0) 1 us))
  nil)

(defun wifi-start (slot)
  "SLOT's frame from its header, and its first phase"
  (declare (type u32 slot))
  (let ((at (ash (logand (wreg (wifi-slot-reg slot)) #x0FFF) 1)))
    (declare (type u32 at))
    (setf (aref *wifi-tx-at* slot) at
          (aref *wifi-tx-len* slot) (logand (wram (+ at #x0A)) #x3FFF)
          (aref *wifi-tx-fast* slot) (if (= (logand (wram (+ at 8)) #xFF) #x14) 1 0))
    (if (= slot 1)
        ;; CMD: its clients' mask follows the reply time in the frame; the whole exchange must fit in W_CMD_COUNT,
        ;; else it times out (phase 13) 100 microseconds before the count ends
        (let ((clients 0))
          (declare (type u32 clients))
          (setq *wifi-clients* (logand (wram (+ at 38)) *wifi-failed*)
                *wifi-failed* (logand *wifi-failed* *wifi-clients*))
          (dotimes (i 15) (when (logbitp (+ i 1) *wifi-clients*) (setq clients (+ clients 1))))
          (if (> *wifi-cmd* (+ (wifi-preamble slot) (wifi-air-time slot (+ (aref *wifi-tx-len* slot) 32)) 112
                               (* (+ 10 (wreg #x0C4)) clients) 100))
              (wifi-phase slot 0 (wifi-preamble slot))
              (wifi-phase slot 13 (if (> *wifi-cmd* 100) (- *wifi-cmd* 100) 0)))
          (wifi-power 1))
        (wifi-phase slot 0 (wifi-preamble slot))))
  nil)

(defun wifi-fire ()
  "the slots enabled (bit 15) and requested (W_TXREQ) start, while W_RXCNT bit 15 is on"
  (when (logbitp 15 (wreg #x030))
    (let ((start 0))
      (declare (type u16 start))
      (dotimes (s 4)
        (when (logbitp 15 (wreg (wifi-slot-reg s))) (setq start (logior start (ash 1 s)))))
      (setq start (logand start (wreg #x0B0) (lognot (wreg #x0B6))))
      (setf (wreg #x0B6) (logior (wreg #x0B6) start))
      (dotimes (s 4)
        (when (logbitp s start)
          (when (= s 1) (setq *wifi-failed* #xFFFE))
          (wifi-start s)))))
  nil)

(defun wifi-next-slot ()
  "with none in the air and the transceiver powered, the first of W_TXBUSY: the beacon, LOC3, LOC2, CMD, LOC1. A
   store through the areas at 1000h and 6000h can set any bit of it, with no frame started: the others name no slot"
  (let ((busy (logand (wreg #x0B6) #x1F)))
    (when (and (= *wifi-tx* 255) (/= busy 0) (not (logbitp 9 (wreg #x03C))))
      (setq *wifi-tx*
            (cond ((logbitp 4 busy) 4) ((logbitp 3 busy) 3) ((logbitp 2 busy) 2) ((logbitp 1 busy) 1) (t 0)))))
  nil)

(defun wifi-seqno-next () (setf (wreg #x210) (logand (+ (wreg #x210) 1) #x0FFF)) nil)

(defun wifi-send (slot)
  "what sending SLOT's frame writes to the RAM: the sequence number, a WEP frame's check"
  (declare (type u32 slot))
  (let ((at (aref *wifi-tx-at* slot)))
    (declare (type u32 at))
    (when (and (= (logand (wram (+ at 4)) #xFF) 0) (not (and (= slot 1) (logbitp 14 (wreg #x090)))))
      (unless (logbitp 2 (wreg #x194)) (setf (wram (+ at 34)) (logand (ash (wreg #x210) 4) #xFFFF)))
      (wifi-seqno-next))
    (when (and (logbitp 14 (wram (+ at 12))) (logbitp 15 (wreg #x032)))
      (let ((check (logand (wrap 32 (- (+ at 12 (aref *wifi-tx-len* slot)) 7)) #xFFFFFFFE)))
        (declare (type u32 check))
        (setf (wram check) #x4466 (wram (+ check 2)) #x2233))))
  nil)

(defun wifi-cmd-over ()
  (setf (wreg #x0B6) (logand (wreg #x0B6) #xFFFD)
        (wreg #x090) (logand (wreg #x090) #x7FFF))
  (wifi-status 1)
  (wifi-irq #x1000)
  (wifi-fire)
  nil)

(defun wifi-phase-end (slot)
  "SLOT's phase is over -> T when its transmission is"
  (declare (type u32 slot))
  (let ((at (aref *wifi-tx-at* slot)) (done nil))
    (declare (type u32 at))
    (case (aref *wifi-tx-phase* slot)
      (0 (wifi-irq #x0080)                    ; the preamble is sent
         (wifi-status 3)
         (wifi-phase slot 1 (wifi-air-time slot (aref *wifi-tx-len* slot)))
         (setf (wreg #x268) (ash at -1))
         (wifi-send slot))
      (1 (unless (= slot 1) (setf (wram at) 1))
         (setf (wram (+ at 4)) (logand (wram (+ at 4)) #x00FF))
         (if (= slot 1)
             (let ((clients 0))
               (declare (type u32 clients))
               (when (logbitp 14 (wreg #x008)) (setf (wreg #x0B8) #x0800) (wifi-irq #x0002))
               (wifi-status 5)
               (dotimes (i 15) (when (logbitp (+ i 1) *wifi-clients*) (setq clients (+ clients 1))))
               (wifi-phase slot 2 (+ 112 (* (+ 10 (wreg #x0C4)) clients))))
             (progn
               (setf (wreg #x0B6) (logand (wreg #x0B6) (lognot (ash 1 slot))))
               (if (= slot 4)
                   (when (logbitp 15 (wreg #x008)) (setf (wreg #x0B8) #x0301) (wifi-irq #x0002))
                   (progn (setf (wreg #x0B8) (case slot (0 #x0001) (2 #x1001) (t #x2001)))
                          (wifi-irq #x0002)
                          (setf (wreg (wifi-slot-reg slot)) (logand (wreg (wifi-slot-reg slot)) #x7FFF))))
               (wifi-status 1)
               (wifi-fire)
               (setq done t))))
      (2 (wifi-irq #x0080)                    ; no client replied: the acknowledgement, the failures counted
         (wifi-status 8)
         (setf (wreg #x268) #x0FC0)
         (wifi-phase slot 3 (wifi-air-time slot 32))
         (dotimes (i 15)
           (when (logbitp (+ i 1) *wifi-failed*)
             (let* ((off (+ #x1D0 (logand (+ i 1) #x0E))) (sh (* 8 (logand (+ i 1) 1)))
                    (n (logand (+ (ash (wreg off) (- sh)) 1) #xFF)))
               (declare (type u32 off sh n))
               (setf (wreg off) (logior (logand (wreg off) (lognot (ash #xFF sh)) #xFFFF) (ash n sh)))))))
      (3 (setf (wram at) (if (= *wifi-failed* 0) 1 5)
               (wram (+ at 2)) *wifi-failed*)
         (when (= *wifi-failed* 0)
           (let ((n (logand (wram (+ at 4)) #xFF)))
             (declare (type u32 n))
             (setf (wram (+ at 4)) (if (< n #xFF) (+ n 1) n))))
         (wifi-seqno-next)
         (when (logbitp 13 (wreg #x008)) (setf (wreg #x0B8) #x0B01) (wifi-irq #x0002))
         (wifi-cmd-over)
         (setq done t))
      (t (setf (wram at) 5)                   ; phase 13: no time left for the CMD
         (wifi-seqno-next)
         (wifi-cmd-over)
         (setq done t)))
    done))

;;; ---- the beacon's time -------------------------------------------------------------------------------------

(defun wifi-beacon (source)
  "the beacon's time, interrupt 14: by W_US_COMPARE (SOURCE 0), W_BEACONCOUNT1 (1) or W_US_COMPARECNT bit 1 (2)"
  (declare (type u8 source))
  (when (/= source 2) (setf (wreg #x11C) (wreg #x08C)))
  (when (and (logbitp 0 (wreg #x0EA)) (not (and (= source 1) (= *wifi-block* 1))))
    (wifi-irq #x4000)
    (setf (wreg #x134) #xFFFF (wreg #x0B0) (logand (wreg #x0B0) #xFFF2))
    (when (logbitp 15 (wreg #x080))
      (wifi-start 4)
      (setf (wreg #x0B6) (logior (wreg #x0B6) #x0010)))
    (when (= (wreg #x088) 0) (setf (wreg #x088) (wreg #x08E)))
    (setf (wreg #x088) (logand (+ (wreg #x088) #xFFFF) #xFFFF)))
  nil)

(defun wifi-ms-tick ()
  "W_US_COUNT reached a multiple of 1024: the compare, then the two beacon counters"
  (when (and (logbitp 0 (wreg #x0EA))
             (= (logand *wifi-count* #xFFFFFFFFFFFFFC00)
                (logior (wreg #x0F0) (ash (wreg #x0F2) 16) (ash (wreg #x0F4) 32) (ash (wreg #x0F6) 48))))
    (setq *wifi-block* 0)
    (wifi-beacon 0))
  (when (/= (wreg #x11C) 0)
    (setf (wreg #x11C) (- (wreg #x11C) 1))
    (when (= (wreg #x11C) 0) (wifi-beacon 1)))
  (when (= (wreg #x11C) 0) (setf (wreg #x11C) (wreg #x08C)))
  (when (/= (wreg #x134) 0)
    (setf (wreg #x134) (- (wreg #x134) 1))
    (when (= (wreg #x134) 0)
      (wifi-irq #x2000)
      ;; the transceiver sleeps by itself in power saving mode 0 alone
      (when (and (= (logand (wreg #x006) 7) 0) (not (logbitp 1 (wreg #x038)))) (wifi-power 2))))
  nil)

;;; ---- time -------------------------------------------------------------------------------------------------

(defun wifi-now ()
  "the guest's microsecond"
  (+ (* (floor *cycles* +bus-hz+) 1000000) (floor (* (mod *cycles* +bus-hz+) 1000000) +bus-hz+)))

(defun wifi-cycle (us)
  "the first bus cycle of microsecond US"
  (declare (type u64 us))
  (+ (* (floor us 1000000) +bus-hz+) (floor (+ (* (mod us 1000000) +bus-hz+) 999999) 1000000)))

(defun wifi-clock-p () (and (logbitp 1 *powcnt2*) (not (logbitp 0 (wreg #x036)))))
(defun wifi-counting-p () (and (wifi-clock-p) (logbitp 0 (wreg #x0E8))))

(defun wifi-pre-point ()
  "the microsecond of a 1024 at which interrupt 15 comes, W_PRE_BEACON before the beacon"
  (let ((point (- #x3FF (logand (wreg #x110) #x3FF))))
    (declare (type u32 point))
    (if (= point 0) 1 point)))

(defun wifi-pre-ahead-p ()
  "does interrupt 15 come in this 1024 microseconds or those after it with the same W_BEACONCOUNT1?"
  (and (logbitp 0 (wreg #x0EA)) (= (wreg #x11C) (ash (wreg #x110) -10))))

(defun wifi-ahead ()
  "the microseconds to the next step, at least 1, +WIFI-NEVER+ for none"
  (let ((d +wifi-never+))
    (declare (type u32 d))
    (when (wifi-clock-p)
      (when (/= *wifi-warm* 0) (setq d *wifi-warm*))
      (when (/= *wifi-tx* 255)
        ;; a slot whose W_TXBUSY bit a store set, with no frame started, has none left: its phase is over at the
        ;; next microsecond (melonDS's step passes there too), and WIFI-RUN always goes on
        (setq d (min d (max 1 (aref *wifi-tx-left* *wifi-tx*)))))
      (when (wifi-counting-p)
        (let* ((at (logand *wifi-count* #x3FF)) (ms (- 1024 at)) (point (wifi-pre-point)))
          (declare (type u32 at ms point))
          (when (< ms d) (setq d ms))
          (when (and (wifi-pre-ahead-p) (> point at) (< (- point at) d)) (setq d (- point at))))))
    d))

(defmacro wifi-less (v d) "V counted down by D, to 0" `(if (< ,d ,v) (- ,v ,d) 0))

(defun wifi-pass (d)
  "D microseconds pass, no more than to the next step, and what is due then happens"
  (declare (type u64 d))
  (setq *wifi-stamp* (+ *wifi-stamp* d))
  (when (and (> d 0) (wifi-clock-p))
    (let ((warm *wifi-warm*) (counting (wifi-counting-p)) (slot *wifi-tx*))
      (declare (type u32 warm slot))
      (setf (wreg #x10C) (wifi-less (wreg #x10C) d))
      (when (logbitp 0 (wreg #x0EE)) (setq *wifi-cmd* (wifi-less *wifi-cmd* d)))
      (setq *wifi-warm* (wifi-less *wifi-warm* d))
      (when counting (setq *wifi-count* (wrap 64 (+ *wifi-count* d))))
      (when (/= slot 255)
        (setf (aref *wifi-tx-left* slot) (wifi-less (aref *wifi-tx-left* slot) d))
        (when (= (aref *wifi-tx-phase* slot) 1)    ; W_RXTX_ADDR follows the halfwords sent
          (setf (wreg #x268)
                (logand (+ (ash (aref *wifi-tx-at* slot) -1)
                           (floor (- (wifi-air-time slot (aref *wifi-tx-len* slot)) (aref *wifi-tx-left* slot))
                                  (if (= (aref *wifi-tx-fast* slot) 1) 8 16)))
                        #xFFFF))))
      (when (and (/= warm 0) (= *wifi-warm* 0))
        (setf (wreg #x03C) 0)
        (wifi-status 1)
        (wifi-power 0))
      (when counting
        (when (and (wifi-pre-ahead-p) (= (logand *wifi-count* #x3FF) (wifi-pre-point)))
          (wifi-irq #x8000)
          (when (logbitp 0 (wreg #x038)) (wifi-power 1)))
        (when (= (logand *wifi-count* #x3FF) 0) (wifi-ms-tick)))
      (when (and (/= slot 255) (= (aref *wifi-tx-left* slot) 0) (wifi-phase-end slot))
        (setq *wifi-tx* 255)
        (when (logbitp 9 (wreg #x03C))
          (setf (wreg #x0B6) 0 (wreg #x034) 0)
          (wifi-status 9)))))
  nil)

(defun wifi-run ()
  "the Wi-Fi up to now, a step at a time"
  (let ((now (wifi-now)))
    (declare (type u64 now))
    (wifi-next-slot)
    (loop while (let ((d (wifi-ahead)))
                  (and (/= d +wifi-never+) (<= (+ *wifi-stamp* d) now)))
          do (wifi-pass (wifi-ahead))
             (wifi-next-slot))
    (wifi-pass (- now *wifi-stamp*)))
  nil)

(defun wifi-schedule ()
  "the event at the next step"
  (wifi-next-slot)
  (let ((d (wifi-ahead)))
    (declare (type u32 d))
    (board-schedule +ev-wifi+ (if (= d +wifi-never+) +ev-never+ (wifi-cycle (+ *wifi-stamp* d)))))
  nil)

(defun wifi-event ()
  (wifi-run)
  (wifi-schedule)
  nil)

;;; ---- the baseband and RF chips' serial ports ------------------------------------------------------------------

(defun bb-writable-p (r)
  (declare (type u32 r))
  (not (or (= r #x00) (and (>= r #x0D) (<= r #x12)) (and (>= r #x16) (<= r #x1A)) (= r #x27) (= r #x4D)
           (and (>= r #x5D) (<= r #x61)) (= r #x64) (= r #x66) (>= r #x69))))

(defun rf-transfer ()
  "W_RF_DATA2 written: a transfer with the RF chip, of the firmware's type (40h): 3, else 2"
  (let ((data1 (wreg #x17E)) (data2 (wreg #x17C)))
    (declare (type u16 data1 data2))
    (if (= (mem-read 8 (+ +flash-store+ #x40) :le) 3)
        (let ((r (logand (ash data1 -8) #x3F)))
          (case (logand data2 #x0F)
            (6 (setf (wreg #x17E) (logior (logand data1 #xFF00) (logand (aref *wifi-rf* r) #xFF))))
            (5 (setf (aref *wifi-rf* r) (logand data1 #xFF)))))
        (let ((r (logand (ash data2 -2) #x1F)))
          (if (logbitp 7 data2)
              (setf (wreg #x17E) (logand (aref *wifi-rf* r) #xFFFF)
                    (wreg #x17C) (logior (logand data2 #xFFFC) (logand (ash (aref *wifi-rf* r) -16) 3)))
              (setf (aref *wifi-rf* r) (logior data1 (ash (logand data2 3) 16)))))))
  nil)

;;; ---- the registers ---------------------------------------------------------------------------------------------

(defun wifi-count-down (off)
  "a data port's transfer counted by the register at OFF: interrupt 9 (reads) or 8 (writes) at 0"
  (declare (type u32 off))
  (let ((n (wreg off)))
    (when (/= n 0)
      (setf (wreg off) (- n 1))
      (when (= n 1) (wifi-irq (if (= off #x05C) #x0200 #x0100)))))
  nil)

(defun wifi-port-read ()
  "W_RXBUF_RD_DATA: the halfword at W_RXBUF_RD_ADDR, which moves on: round the buffer, over the gap (which the
   DS Lite's then forgets)"
  (let ((at (wreg #x058)) (begin (logand (wreg #x050) #x1FFE)) (end (logand (wreg #x052) #x1FFE)))
    (declare (type u32 at begin end))
    (setf (wreg #x060) (wram at))
    (setq at (+ at 2))
    (when (= at end) (setq at begin))
    (when (= at (wreg #x062))
      (setq at (+ at (ash (wreg #x064) 1)))
      (when (>= at end) (setq at (wrap 32 (- (+ at begin) end))))
      (when (= (wreg #x000) #xC340) (setf (wreg #x064) 0)))
    (setf (wreg #x058) (logand at #x1FFE))
    (wifi-count-down #x05C))
  nil)

(defun wifi-port-write (v)
  "W_TXBUF_WR_DATA: V to the RAM at W_TXBUF_WR_ADDR, which moves on, over the gap"
  (declare (type u16 v))
  (let ((at (wreg #x068)))
    (declare (type u32 at))
    (setf (wram at) v)
    (setq at (+ at 2))
    (when (= at (wreg #x074)) (setq at (+ at (ash (wreg #x076) 1))))
    (setf (wreg #x068) (logand at #x1FFE))
    (wifi-count-down #x06C))
  nil)

(defun wifi-mode-reset (v)
  "W_MODE_RST written with V: bit 0 the transceiver on or off, bits 13 and 14 put registers back"
  (declare (type u16 v))
  (let ((before (logand (wreg #x004) 1)))
    (declare (type u16 before))
    (setf (wreg #x004) (logand v 1))
    (when (/= before (logand v 1))
      (setf (wreg #x27C) (if (logbitp 0 v) #x0005 #x000A))
      (wifi-power 0)))
  (when (logbitp 13 v)
    (setf (wreg #x056) 0 (wreg #x0C0) 0 (wreg #x0C4) 0 (wreg #x1A4) 0 (wreg #x278) #x000F))
  (when (logbitp 14 v)
    (setf (wreg #x006) 0 (wreg #x008) 0 (wreg #x00A) 0 (wreg #x018) 0 (wreg #x01A) 0 (wreg #x01C) 0 (wreg #x020) 0
          (wreg #x022) 0 (wreg #x024) 0 (wreg #x028) 0 (wreg #x02A) 0 (wreg #x02C) #x0707 (wreg #x02E) 0
          (wreg #x050) #x4000 (wreg #x052) #x4800 (wreg #x084) 0 (wreg #x0BC) #x0001 (wreg #x0D0) #x0401
          (wreg #x0D4) #x0001 (wreg #x0E0) #x0008 (wreg #x0EC) #x3F03 (wreg #x194) 0 (wreg #x198) 0
          (wreg #x1A2) #x0001 (wreg #x224) #x0003 (wreg #x230) #x0047))
  nil)

;; a halfword a register, kept in *WIFI-REGS* by WREG; an offset that is not named here keeps what a write stores
(defdevice nds-wifi :size #x1000 :width 16 :rest (wreg off) :rest-write ((setf (wreg off) v)))
;; read only
(defdevreg nds-wifi id                  #x000 :access :ro :place (wreg #x000))
(defdevreg nds-wifi r-034               #x034 :access :ro :place (wreg #x034))
(defdevreg nds-wifi rx-buf-write-cursor #x054 :access :ro :place (wreg #x054))
(defdevreg nds-wifi tx-slot-reply2      #x098 :access :ro :place (wreg #x098))
(defdevreg nds-wifi tx-req              #x0B0 :access :ro :place (wreg #x0B0))
(defdevreg nds-wifi tx-stat             #x0B8 :access :ro :place (wreg #x0B8))
(defdevreg nds-wifi bb-busy             #x15E :access :ro :place (wreg #x15E))
(defdevreg nds-wifi rf-busy             #x180 :access :ro :place (wreg #x180))
(defdevreg nds-wifi rf-pins             #x19C :access :ro :place (wreg #x19C))
(defdevreg nds-wifi r-1a8               #x1A8 :access :ro :place (wreg #x1A8))
(defdevreg nds-wifi r-1ac               #x1AC :access :ro :place (wreg #x1AC))
(defdevreg nds-wifi r-1c4               #x1C4 :access :ro :place (wreg #x1C4))
(defdevreg nds-wifi tx-seqno            #x210 :access :ro :place (wreg #x210))
(defdevreg nds-wifi rf-status           #x214 :access :ro :place (wreg #x214))
(defdevreg nds-wifi rxtx-addr           #x268 :access :ro :place (wreg #x268))
(defdevreg nds-wifi random #x044 :access :ro :read-acts t
  :read (progn (setq *wifi-lfsr* (logxor (logand *wifi-lfsr* 1)
                                         (logior (ash (logand *wifi-lfsr* #x3FF) 1) (ash *wifi-lfsr* -10))))
               *wifi-lfsr*))
(defdevreg nds-wifi tx-busy #x0B6 :access :ro :place (wreg #x0B6) :read (logand (wreg #x0B6) #x001F))
(defdevreg nds-wifi bb-read #x15C :access :ro :read (if (= (ash (wreg #x158) -12) 6) (aref *wifi-bb* (logand (wreg #x158) #xFF)) 0))
;; the mode, the interrupts and the power
(defdevreg nds-wifi mode-reset #x004 :access :ro :place (wreg #x004) :write ((wifi-mode-reset v)))
(defdevreg nds-wifi mode-wep #x006 :place (wreg #x006) :keep #x007F
  :write ((when (logbitp 1 (wreg #x038))
            (wifi-power-down-mode)
            (unless (= (logand v 7) 3) (setf (wreg #x03C) (logand (wreg #x03C) #x0300)))
            (wifi-power 0))))
(defdevreg nds-wifi irq-flags #x010 :place (wreg #x010) :fields ((flags 0 16 :w1c)))
(defdevreg nds-wifi irq-enable #x012 :place (wreg #x012) :write ((wifi-irq-check (logand (wreg #x010) old))))
(defdevreg nds-wifi aid-low #x028 :place (wreg #x028) :keep #x000F)
(defdevreg nds-wifi aid-full #x02A :place (wreg #x02A) :keep #x07FF)
;; a write with bit 15 fires the slots while the register's bit 15 was on before it
(defdevreg nds-wifi rx-control #x030 :place (wreg #x030) :keep #xFF0E
  :write ((when (logbitp 0 v) (setf (wreg #x054) (wreg #x056)))
          (when (logbitp 7 v) (setf (wreg #x098) (wreg #x094) (wreg #x094) 0))
          (when (logbitp 15 (logand v old)) (wifi-fire))))
(defdevreg nds-wifi power-us #x036 :place (wreg #x036) :keep 3)
(defdevreg nds-wifi power-tx #x038 :place (wreg #x038) :keep 3
  :write ((when (logbitp 1 v) (wifi-power-down-mode) (wifi-power 0))))
(defdevreg nds-wifi power-state #x03C :access :ro :place (wreg #x03C)
  :write ((when (= (logand (wreg #x006) 7) 3)
            (let ((state (logior (logand old #x0300) (logand v 3))))
              (declare (type u16 state))
              (setq state (logand state (if (= (logand state #x0300) #x0200) #xFFFE #xFFFD)))
              (unless (logbitp 9 state) (setq state (logand state #xFEFF)))
              (setf (wreg #x03C) state))
            (wifi-power 0))))
(defdevreg nds-wifi power-force #x040 :place (wreg #x040) :keep #x8001 :write ((wifi-power 0)))
(defdevreg nds-wifi power-down #x048 :place (wreg #x048) :keep 3 :write ((wifi-power-down-mode) (wifi-power 0)))
;; the RAM's two data ports and their addresses
(defdevreg nds-wifi rx-read-data #x060 :access :ro :place (wreg #x060) :read-acts t
  :read (progn (wifi-port-read) (wreg #x060)) :write ((wifi-count-down #x05C)))
(defdevreg nds-wifi tx-write-data #x070 :access :ro :place (wreg #x070) :write ((wifi-port-write v)))
(defdevreg nds-wifi rx-read-addr #x058 :place (wreg #x058) :keep #x1FFE)
(defdevreg nds-wifi rx-gap-addr #x062 :place (wreg #x062) :keep #x1FFE)
(defdevreg nds-wifi tx-write-addr #x068 :place (wreg #x068) :keep #x1FFE)
(defdevreg nds-wifi tx-gap-addr #x074 :place (wreg #x074) :keep #x1FFE)
(defdevreg nds-wifi rx-buf-write-addr #x056 :place (wreg #x056) :keep #x0FFF)
(defdevreg nds-wifi rx-read-cursor #x05A :place (wreg #x05A) :keep #x0FFF)
(defdevreg nds-wifi rx-count #x05C :place (wreg #x05C) :keep #x0FFF)
(defdevreg nds-wifi rx-gap-size #x064 :place (wreg #x064) :keep #x0FFF)
(defdevreg nds-wifi tx-count #x06C :place (wreg #x06C) :keep #x0FFF)
(defdevreg nds-wifi tx-gap-size #x076 :place (wreg #x076) :keep #x0FFF)
;; the transmission slots; CMD is not enabled or disabled once W_CMD_COUNT is 0
(defdevreg nds-wifi tx-slot-cmd #x090 :place (wreg #x090)
  :write ((when (= *wifi-cmd* 0) (setf (wreg #x090) (logior (logand v #x7FFF) (logand old #x8000))))
          (wifi-fire)))
(defdevreg nds-wifi tx-slot-loc (#x0A0 :count 3 :stride 4) :place (wreg (+ #x0A0 (* 4 i))) :write ((wifi-fire)))
(defdevreg nds-wifi tx-req-reset #x0AC :access :ro :place (wreg #x0AC)
  :write ((setf (wreg #x0B0) (logand (wreg #x0B0) (lognot v)))))
(defdevreg nds-wifi tx-req-set #x0AE :access :ro :place (wreg #x0AE)
  :write ((setf (wreg #x0B0) (logior (wreg #x0B0) v)) (wifi-fire)))
(defdevreg nds-wifi tx-slot-reset #x0B4 :place (wreg #x0B4) :keep 0
  :write ((dotimes (k 4)
            (when (logbitp k v) (setf (wreg (wifi-slot-reg k)) (logand (wreg (wifi-slot-reg k)) #x7FFF))))
          (when (logbitp 6 v) (setf (wreg #x098) (logand (wreg #x098) #x7FFF)))
          (when (logbitp 7 v) (setf (wreg #x094) (logand (wreg #x094) #x7FFF)))))
(defdevreg nds-wifi preamble #x0BC :place (wreg #x0BC) :read (logand (wreg #x0BC) 3))
;; the counters and the beacon
(defdevreg nds-wifi us-count-control #x0E8 :place (wreg #x0E8) :keep 1)
(defdevreg nds-wifi us-compare-control #x0EA :access :ro :place (wreg #x0EA)
  :write ((when (logbitp 1 v) (wifi-beacon 2))
          (setf (wreg #x0EA) (logand v 1))))
(defdevreg nds-wifi us-compare0 #x0F0 :place (wreg #x0F0) :keep #xFC00
  :write ((when (logbitp 0 v) (setq *wifi-block* 1))))
(defdevreg nds-wifi us-count0 #x0F8 :place (ldb (byte 16 0) *wifi-count*))
(defdevreg nds-wifi us-count1 #x0FA :place (ldb (byte 16 16) *wifi-count*))
(defdevreg nds-wifi us-count2 #x0FC :place (ldb (byte 16 32) *wifi-count*))
(defdevreg nds-wifi us-count3 #x0FE :place (ldb (byte 16 48) *wifi-count*))
(defdevreg nds-wifi cmd-count #x118 :access :ro :place (wreg #x118) :read (floor (+ *wifi-cmd* 9) 10)
  :write ((setq *wifi-cmd* (* v 10))))
;; the baseband and RF chips
(defdevreg nds-wifi bb-control #x158 :place (wreg #x158)
  :write ((let ((r (logand v #xFF)))
            (when (and (= (ash v -12) 5) (bb-writable-p r))
              (setf (aref *wifi-bb* r) (logand (wreg #x15A) #xFF))))))
(defdevreg nds-wifi rf-data2 #x17C :place (wreg #x17C) :write ((rf-transfer)))
(defdevreg nds-wifi rf-control #x184 :place (wreg #x184) :keep #x413F)
;; the error counters: a read clears one
(defdevreg nds-wifi errors (#x1D0 :count 8 :stride 2) :place (wreg (+ #x1D0 (* 2 i))) :read-acts t
  :read (let ((n (wreg (+ #x1D0 (* 2 i))))) (setf (wreg (+ #x1D0 (* 2 i))) 0) n))
(defdevreg nds-wifi irq-set #x21C :access :ro :place (wreg #x21C) :write ((wifi-irq (logand v #xFBFF))))
(define-device-access nds-wifi :read wifi-reg-read :write wifi-reg-write)

;;; ---- the bus -----------------------------------------------------------------------------------------------

;; the window by halfwords, 32 KiB again and again: the registers, a hole, the RAM, and elsewhere the registers'
;; halfwords without their effects. A byte has no line: a bus has 8 where it has 16, and WIFI-READ takes its byte from a halfword
(defbusmap wifi-window (:bits 15 :order :le :sizes (8 16) :aligned :even :open #xFF)
  (registers #x0000 #x1000 :sizes (16) :read (wifi-reg-read off) :write (wifi-reg-write off v))
  (hole      #x2000 #x2000 :sizes (16) :read #xFFFF :write :ignored)
  (ram       #x4000 #x2000 :sizes (16) :read (wram off) :write (setf (wram off) v))
  (shadow    #x0000 #x8000 :sizes (16) :mirror #x1000 :read (wreg off) :write (setf (wreg off) v)))

(defun wifi-read16 (a)
  (declare (type u32 a))
  (let ((v 0))
    (declare (type u32 v))
    (when (logbitp 1 *powcnt2*)
      (wifi-run)
      (setq v (wifi-window-read16 a))
      (wifi-schedule))
    v))

(defun wifi-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (when (logbitp 1 *powcnt2*)
    (wifi-run)
    (wifi-window-write16 a v)
    (wifi-schedule))
  nil)

(defun wifi-read (width a)
  "WIDTH bits at A, 04800000h-0480FFFFh"
  (declare (type u8 width) (type u32 a))
  (case width
    (32 (let ((low (wifi-read16 a)))
          (logior low (ash (wifi-read16 (+ a 2)) 16))))
    (16 (wifi-read16 a))
    (t (logand (ash (wifi-read16 a) (- (* 8 (logand a 1)))) #xFF))))

(defun wifi-write (width a v)
  (declare (type u8 width) (type u32 a v))
  (case width
    (32 (wifi-write16 a (ldb (byte 16 0) v))
        (wifi-write16 (+ a 2) (ldb (byte 16 16) v)))
    (16 (wifi-write16 a (ldb (byte 16 0) v))))
  nil)

(defun powcnt2-write (v)
  "POWCNT2: the Wi-Fi's clock stands still without its bit 1"
  (declare (type u16 v))
  (wifi-run)
  (setq *powcnt2* (logand v 3))
  (wifi-schedule)
  nil)
