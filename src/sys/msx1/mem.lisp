;;;; mem.lisp - MSX1 primary slot banking, keyboard/joystick I/O, and Z80 bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Primary slot register (i8255 Port A, port A8h):
;;;;   bits 1..0 -> Page 0 (0000h-3FFFh)
;;;;   bits 3..2 -> Page 1 (4000h-7FFFh)
;;;;   bits 5..4 -> Page 2 (8000h-BFFFh)
;;;;   bits 7..6 -> Page 3 (C000h-FFFFh)
;;;; Slot assignment:
;;;;   Slot 0: 32 KiB BIOS ROM (0000h-7FFFh)
;;;;   Slot 1: Cartridge ROM (4000h-BFFFh for <=32 KiB, or 0000h-FFFFh for >32 KiB)
;;;;   Slot 2: Empty (reads FFh)
;;;;   Slot 3: 64 KiB Main RAM (0000h-FFFFh)
;;;;
;;;; Z80 I/O map:
;;;;   98h       TMS9918A VRAM data port (R/W)
;;;;   99h       TMS9918A status (R) / register & address latch (W)
;;;;   A0h       AY-3-8910 register address latch (W)
;;;;   A1h       AY-3-8910 data write (W)
;;;;   A2h       AY-3-8910 data read (R)
;;;;   A8h-ABh   Intel 8255A PPI Ports A, B, C, Control (R/W)

(in-package :sys.msx1)

(declaim (type (simple-array u8 (2)) *msx-joy*)
         (type (simple-array u8 (16)) *msx-keys*))

;; Active-low MSX joystick state (bit 0 Up, 1 Down, 2 Left, 3 Right, 4 Trig A, 5 Trig B)
(defparameter *msx-joy* (make-array 2 :element-type 'u8 :initial-element #xFF))
;; Active-low 11-row MSX keyboard matrix (padded to 16 rows)
(defparameter *msx-keys* (make-array 16 :element-type 'u8 :initial-element #xFF))

;; PSG register 15's bit 6 selects the joystick that port A reads, PPI port C the keyboard row of port B
(defun msx1-joy-latch ()
  (ay-set-port-a (aref *msx-joy* (ldb (byte 1 6) (ay-port-b-out))))
  nil)

(defun msx1-kbd-latch ()
  (ppi-set-in 1 (aref *msx-keys* (logand (ppi-out-c) #x0F)))
  nil)

(defun msx1-psg-read ()
  (msx1-joy-latch)
  (ay-read-data))

(defun msx1-kbd-read ()
  (msx1-kbd-latch)
  (ppi-read 1))

(defun msx1-io-power-on ()
  (setf (aref *msx-joy* 0) #xFF (aref *msx-joy* 1) #xFF)
  (dotimes (i 16) (setf (aref *msx-keys* i) #xFF))
  (ay-set-port-a #xFF)
  (ppi-set-in 1 #xFF)
  nil)

(defun msx1-pad-set (player mask)
  "map generic host pad MASK (bits: 0=A, 1=B, 4=Up, 5=Down, 6=Left, 7=Right) to active-low MSX joystick"
  (declare (type u8 player) (type u16 mask))
  (let ((p (logand player 1))
        (j #xFF))
    (declare (type u8 p j))
    (when (logbitp 4 mask) (setq j (logand j #xFE))) ; Up
    (when (logbitp 5 mask) (setq j (logand j #xFD))) ; Down
    (when (logbitp 6 mask) (setq j (logand j #xFB))) ; Left
    (when (logbitp 7 mask) (setq j (logand j #xF7))) ; Right
    (when (logbitp 0 mask) (setq j (logand j #xEF))) ; Trigger A
    (when (logbitp 1 mask) (setq j (logand j #xDF))) ; Trigger B
    (setf (aref *msx-joy* p) j)
    (msx1-joy-latch))
  nil)

(defun msx1-key-row-set (row mask)
  "set active-low keyboard matrix byte MASK for MSX keyboard row ROW (0..15)"
  (declare (type u8 row mask))
  (setf (aref *msx-keys* (logand row #x0F)) mask)
  (msx1-kbd-latch)
  nil)

;;; ---- Z80 bus (src/isa/z80/bus.lisp): 64 KiB of slots, and the ports -------------------------------

;; Each page has the slot that two bits of PPI port A name. A cartridge of up to 32 KiB (cartN) stands in pages
;; 1 and 2, a longer one (romN) from 0000h on.
(defbusmap msx1 (:bits 16 :sizes (8) :open #xFF :peek (8 (8 isa.z80::z80-rec-peek8))
                 :rom-p isa.z80::z80-rec-code-p :for ((isa.z80::z80-bus)))
  ;; page 0
  (bios0 #x0000 #x4000 :rom +bios+ :from #x0000 :limit *bios-size* :when (= (ldb (byte 2 0) (ppi-out-a)) 0))
  (rom0 #x0000 #x4000 :rom +cart+ :from #x0000 :limit *cart-size*
        :when (and (= (ldb (byte 2 0) (ppi-out-a)) 1) (> *cart-size* #x8000)))
  (ram0 #x0000 #x4000 :ram (+ +ram+ #x0000) :when (= (ldb (byte 2 0) (ppi-out-a)) 3))
  ;; page 1
  (bios1 #x4000 #x4000 :rom +bios+ :from #x4000 :limit *bios-size* :when (= (ldb (byte 2 2) (ppi-out-a)) 0))
  (cart1 #x4000 #x4000 :rom +cart+ :from #x0000 :wraps *cart-size*
         :when (and (= (ldb (byte 2 2) (ppi-out-a)) 1) (< 0 *cart-size* #x8001)))
  (rom1 #x4000 #x4000 :rom +cart+ :from #x4000 :limit *cart-size*
        :when (and (= (ldb (byte 2 2) (ppi-out-a)) 1) (> *cart-size* #x8000)))
  (ram1 #x4000 #x4000 :ram (+ +ram+ #x4000) :when (= (ldb (byte 2 2) (ppi-out-a)) 3))
  ;; page 2
  (bios2 #x8000 #x4000 :rom +bios+ :from #x8000 :limit *bios-size* :when (= (ldb (byte 2 4) (ppi-out-a)) 0))
  (cart2 #x8000 #x4000 :rom +cart+ :from #x4000 :wraps *cart-size*
         :when (and (= (ldb (byte 2 4) (ppi-out-a)) 1) (< 0 *cart-size* #x8001)))
  (rom2 #x8000 #x4000 :rom +cart+ :from #x8000 :limit *cart-size*
        :when (and (= (ldb (byte 2 4) (ppi-out-a)) 1) (> *cart-size* #x8000)))
  (ram2 #x8000 #x4000 :ram (+ +ram+ #x8000) :when (= (ldb (byte 2 4) (ppi-out-a)) 3))
  ;; page 3
  (bios3 #xC000 #x4000 :rom +bios+ :from #xC000 :limit *bios-size* :when (= (ldb (byte 2 6) (ppi-out-a)) 0))
  (rom3 #xC000 #x4000 :rom +cart+ :from #xC000 :limit *cart-size*
        :when (and (= (ldb (byte 2 6) (ppi-out-a)) 1) (> *cart-size* #x8000)))
  (ram3 #xC000 #x4000 :ram (+ +ram+ #xC000) :when (= (ldb (byte 2 6) (ppi-out-a)) 3)))

(defun msx1-update-irq ()
  "drive Z80 maskable IRQ line from TMS9918A VBlank interrupt"
  (setf (z80-irq *cpu*) (tms-irq-p))
  nil)

;; a write to the PPI's port A or control may change the slots: the recompiled blocks are dropped
(defbusmap isa.z80::z80-io (:bits 8 :sizes (8) :open #xFF)
  (vdp-data #x98 1 :read (tms-read-data) :write (tms-write-data v))
  (vdp-ctrl #x99 1 :read (tms-read-status) :write (tms-write-ctrl v) :after (msx1-update-irq))
  (psg-addr #xA0 1 :write (ay-write-addr v))
  (psg-write #xA1 1 :write (ay-write-data v) :after-write (msx1-joy-latch))
  (psg-read #xA2 1 :read (msx1-psg-read))
  (ppi-a #xA8 1 :read (ppi-read 0) :write (ppi-write 0 v)
         :after-write (progn (isa.z80::z80-rec-invalidate) (msx1-kbd-latch)))
  (ppi-b #xA9 1 :read (msx1-kbd-read) :write (ppi-write 1 v) :after-write (msx1-kbd-latch))
  (ppi-c #xAA 1 :read (ppi-read 2) :write (ppi-write 2 v) :after-write (msx1-kbd-latch))
  (ppi-ctrl #xAB 1 :read (ppi-read 3) :write (ppi-write 3 v)
            :after-write (progn (isa.z80::z80-rec-invalidate) (msx1-kbd-latch))))
