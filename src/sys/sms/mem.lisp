;;;; mem.lisp - Sega Master System memory map, Sega mapper, joypads and Z80 bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.sms)

(declaim (type u8 *bank0* *bank1* *bank2* *ram-ctrl* *pad-dc* *pad-dd*))
(defparameter *bank0* 0)
(defparameter *bank1* 1)
(defparameter *bank2* 2)
(defparameter *ram-ctrl* 0)
(defparameter *pad-dc* #xFF)
(defparameter *pad-dd* #xFF)

(defun sms-mem-power-on ()
  (setq *bank0* 0 *bank1* 1 *bank2* 2 *ram-ctrl* 0 *pad-dc* #xFF *pad-dd* #xFF)
  nil)

(defun sms-pad-set (player mask)
  "map generic host pad MASK (0=A, 1=B, 4=Up, 5=Down, 6=Left, 7=Right) to active-low DCh/DDh"
  (declare (type u8 player) (type u16 mask))
  (if (= (logand player 1) 0)
      (let ((dc (logior (logand *pad-dc* #xC0) #x3F)))
        (declare (type u8 dc))
        (when (logbitp 4 mask) (setq dc (logand dc #xFE))) ; P1 Up
        (when (logbitp 5 mask) (setq dc (logand dc #xFD))) ; P1 Down
        (when (logbitp 6 mask) (setq dc (logand dc #xFB))) ; P1 Left
        (when (logbitp 7 mask) (setq dc (logand dc #xF7))) ; P1 Right
        (when (logbitp 0 mask) (setq dc (logand dc #xEF))) ; P1 B1
        (when (logbitp 1 mask) (setq dc (logand dc #xDF))) ; P1 B2
        (setq *pad-dc* dc))
      (let ((dc (logior (logand *pad-dc* #x3F) #xC0))
            (dd #xFF))
        (declare (type u8 dc dd))
        (when (logbitp 4 mask) (setq dc (logand dc #xBF))) ; P2 Up
        (when (logbitp 5 mask) (setq dc (logand dc #x7F))) ; P2 Down
        (when (logbitp 6 mask) (setq dd (logand dd #xFE))) ; P2 Left
        (when (logbitp 7 mask) (setq dd (logand dd #xFD))) ; P2 Right
        (when (logbitp 0 mask) (setq dd (logand dd #xFB))) ; P2 B1
        (when (logbitp 1 mask) (setq dd (logand dd #xF7))) ; P2 B2
        (setq *pad-dc* dc *pad-dd* dd)))
  nil)

(defun sms-update-irq ()
  (setf (z80-irq *cpu*) (vdp-irq-p))
  nil)

;;; ---- the bus (Z80, src/isa/z80/bus.lisp) -------------------------------------------------------

(defun sms-bank (bank)
  "where the 16 KiB page BANK begins in the cartridge, whose pages repeat past its last"
  (declare (type u8 bank))
  (ash (mod bank (max 1 (ash (+ *cart-size* #x3FFF) -14))) 14))

;; the first KiB is page 0 whatever slot 0 shows; the mapper's registers listen to the writes of the RAM's last bytes
(defbusmap sms (:bits 16 :sizes (8) :open #xFF :peek ((8 isa.z80::z80-rec-peek8)) :rom-p isa.z80::z80-rec-code-p
                :for ((isa.z80::z80-bus)))
  (first    #x0000 #x0400 :rom +cart+ :limit *cart-size*)
  (slot0    #x0400 #x3C00 :rom +cart+ :from (+ (sms-bank *bank0*) #x400) :limit *cart-size*)
  (slot1    #x4000 #x4000 :rom +cart+ :from (sms-bank *bank1*) :limit *cart-size*)
  (sram     #x8000 #x4000 :ram +sram+ :from (* (ldb (byte 1 2) *ram-ctrl*) #x4000) :when (logbitp 3 *ram-ctrl*))
  (slot2    #x8000 #x4000 :rom +cart+ :from (sms-bank *bank2*) :limit *cart-size*)
  (ram      #xC000 #x4000 :ram +ram+ :mirror #x2000 :also t)
  (ram-ctrl #xFFFC 1 :value *ram-ctrl* :after-write (isa.z80::z80-rec-invalidate))
  (bank0    #xFFFD 1 :value *bank0* :after-write (isa.z80::z80-rec-invalidate))
  (bank1    #xFFFE 1 :value *bank1* :after-write (isa.z80::z80-rec-invalidate))
  (bank2    #xFFFF 1 :value *bank2* :after-write (isa.z80::z80-rec-invalidate)))

;; the board decodes A7, A6 and A0
(defbusmap isa.z80::z80-io (:bits 8 :sizes (8) :open #xFF)
  (psg       (:decode #xC0 #x40) :write (sn-write v))
  (v-counter (:decode #xC1 #x40) :read (logand *scanline* #xFF))
  (h-counter (:decode #xC1 #x41) :read (logand (ash *line-cycles* -1) #xFF))
  (vdp-data  (:decode #xC1 #x80) :read (vdp-read-data) :write (vdp-write-data v))
  (vdp-ctrl  (:decode #xC1 #x81) :read (vdp-read-status) :write (vdp-write-ctrl v) :after (sms-update-irq))
  (pad-dc    (:decode #xC1 #xC0) :value *pad-dc* :access :ro)
  (pad-dd    (:decode #xC1 #xC1) :value *pad-dd* :access :ro))
