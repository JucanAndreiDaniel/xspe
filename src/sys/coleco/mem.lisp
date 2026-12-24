;;;; mem.lisp - ColecoVision memory map, dual-mode controller ports, and Z80 bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Z80 memory map:
;;;;   0000h-1FFFh   8 KiB BIOS ROM (or built-in NMI/RST trampoline when no BIOS)
;;;;   6000h-7FFFh   1 KiB Work RAM mirrored 8x (addr & 03FFh)
;;;;   8000h-FFFFh   32 KiB Cartridge ROM
;;;;
;;;; Z80 I/O map (decoded by A7..A5):
;;;;   W 80h-9Fh     select keypad mode (*ctrl-mode* = 0)
;;;;   R/W A0h-BFh   TMS9918A VDP (bit 0 = 0 Data, bit 0 = 1 Status/Control; VBlank -> Z80 NMI)
;;;;   W C0h-DFh     select joystick mode (*ctrl-mode* = 1)
;;;;   W E0h-FFh     SN76489 PSG write
;;;;   R E0h-FFh     Controller read (bit 1 = 0 Player 1, bit 1 = 1 Player 2)

(in-package :sys.coleco)

(declaim (type (simple-array u8 (2)) *joy-state* *key-state*))

;; Active-low joystick (bit 0 Up, 1 Right, 2 Down, 3 Left, 6 Fire L) and keypad (bits 3..0 code, 6 Fire R)
(defparameter *joy-state* (make-array 2 :element-type 'u8 :initial-element #xFF))
(defparameter *key-state* (make-array 2 :element-type 'u8 :initial-element #xFF))

(defun coleco-io-power-on ()
  (setf (aref *joy-state* 0) #xFF (aref *joy-state* 1) #xFF
        (aref *key-state* 0) #xFF (aref *key-state* 1) #xFF)
  (setq *ctrl-mode* 1)
  nil)

(defun coleco-pad-set (player mask)
  "map generic host pad MASK (0=A/FireL, 1=B/FireR, 4=Up, 5=Down, 6=Left, 7=Right) to ColecoVision controller"
  (declare (type u8 player) (type u16 mask))
  (let ((p (logand player 1))
        (j #xFF)
        (k (logior (logand (aref *key-state* (logand player 1)) #xBF) #x40)))
    (declare (type u8 p j k))
    (when (logbitp 4 mask) (setq j (logand j #xFE))) ; Up (bit 0)
    (when (logbitp 7 mask) (setq j (logand j #xFD))) ; Right (bit 1)
    (when (logbitp 5 mask) (setq j (logand j #xFB))) ; Down (bit 2)
    (when (logbitp 6 mask) (setq j (logand j #xF7))) ; Left (bit 3)
    (when (logbitp 0 mask) (setq j (logand j #xBF))) ; Left Fire (bit 6)
    (when (logbitp 1 mask) (setq k (logand k #xBF))) ; Right Fire (bit 6 in keypad mode)
    (setf (aref *joy-state* p) j
          (aref *key-state* p) k))
  nil)

(defun coleco-keypad-set (player code)
  "set ColecoVision 4-bit keypad CODE (0..15; 15 = released) for PLAYER (0..1)"
  (declare (type u8 player code))
  (let ((p (logand player 1)))
    (declare (type u8 p))
    (setf (aref *key-state* p) (logior (logand (aref *key-state* p) #xF0) (logand code #x0F))))
  nil)

;;; ---- Z80 bus (src/isa/z80/bus.lisp): 64 KiB of memory, and the ports ------------------------------

(defbusmap coleco (:bits 16 :sizes (8) :open #xFF :peek (8 (8 isa.z80::z80-rec-peek8))
                   :rom-p isa.z80::z80-rec-code-p :for ((isa.z80::z80-bus)))
  (bios #x0000 #x2000 :rom +bios+)
  (ram  #x6000 #x2000 :ram +ram+ :mirror #x400)
  (cart #x8000 #x8000 :rom +cart+ :wraps *cart-size* :when (> *cart-size* 0)))

(defun coleco-update-nmi ()
  "wire TMS9918A VBlank interrupt line directly to Z80 NMI"
  (setf (z80-nmi *cpu*) (tms-irq-p))
  nil)

;; the pads are read by bit 1 of the port, as joystick or as keypad by *ctrl-mode*
(defbusmap isa.z80::z80-io (:bits 8 :sizes (8) :open #xFF)
  (keypad-mode (:decode #xE0 #x80) :write (setq *ctrl-mode* 0))
  (vdp-data (:decode #xE1 #xA0) :read (tms-read-data) :write (tms-write-data v))
  (vdp-ctrl (:decode #xE1 #xA1) :read (tms-read-status) :write (tms-write-ctrl v) :after (coleco-update-nmi))
  (joystick-mode (:decode #xE0 #xC0) :write (setq *ctrl-mode* 1))
  (joystick (:decode #xE0 #xE0) :value (aref *joy-state* (logand (ash off -1) 1)) :access :ro
            :when (= *ctrl-mode* 1))
  (keypad (:decode #xE0 #xE0) :value (aref *key-state* (logand (ash off -1) 1)) :access :ro)
  (psg (:decode #xE0 #xE0) :write (sn-write v)))
