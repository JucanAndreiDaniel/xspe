;;;; mem.lisp - the Neo Geo 68000's 24-bit memory map, I/O registers and bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 24-bit address space (big-endian):
;;;;   000000h-0FFFFFh  P-ROM bank 0 (000000h-00007Fh switchable with BIOS vectors)
;;;;   100000h-1FFFFFh  64 KiB 68000 Work RAM (mirrored)
;;;;   200000h-2FFFFFh  Bankswitched P-ROM window (bank register at 2FFFF0h-2FFFFFh)
;;;;   300000h-30FFFFh  R even: REG_P1CNT; R odd: REG_DIPSW; W: REG_WATCHDOG
;;;;   320000h-32FFFFh  R/W even: REG_SOUND; R odd: REG_STATUS_A
;;;;   340000h-34FFFFh  R even: REG_P2CNT
;;;;   380000h-38FFFFh  R even: REG_STATUS_B; W: system output latches
;;;;   3A0000h-3AFFFFh  W odd: system latches (shadow, BIOS/ROM vectors, SRAM lock, palette bank)
;;;;   3C0000h-3CFFFFh  LSPC2 16-bit registers
;;;;   400000h-7FFFFFh  Palette RAM (8 KiB active bank, mirrored)
;;;;   800000h-BFFFFFh  Memory Card (2 KiB on odd bytes)
;;;;   C00000h-CFFFFFh  System BIOS (128 KiB, mirrored)
;;;;   D00000h-DFFFFFh  Backup RAM (64 KiB MVS SRAM, writes gated by *SRAM-UNLOCKED*)

(in-package :sys.neogeo)

(declaim (type u8 *bios-vectors* *sram-unlocked* *prom-bank* *dipsw* *p1-cnt* *p2-cnt* *status-b*))
(defparameter *bios-vectors* 0)         ; 1: 000000h-00007Fh reads BIOS vectors
(defparameter *sram-unlocked* 0)        ; 1: writes to D00000h Backup RAM enabled
(defparameter *prom-bank* 0)            ; 1 MiB bank index for 200000h-2FFFFFh
(defparameter *dipsw* #xFF)             ; MVS DIP switches (active-low: FFh = all off)
(defparameter *p1-cnt* #xFF)            ; Player 1 inputs (active-low)
(defparameter *p2-cnt* #xFF)            ; Player 2 inputs (active-low)
(defparameter *status-b* #x0F)          ; Start/Select active-low (low 4 bits = 1)
;; Work RAM
(define-code-watch :base #x100000 :bytes #x10000 :views (0))

(defun mem-power-on ()
  (setq *bios-vectors* (if (> *bios-size* 0) 1 0)
        *sram-unlocked* 0
        *prom-bank* 0
        *dipsw* #xFF
        *p1-cnt* #xFF
        *p2-cnt* #xFF
        *status-b* #x0F)
  (dotimes (i #x10000) (mem-write 8 (+ +ram+ i) 0))
  (dotimes (i #x10000) (mem-write 8 (+ +sram+ i) 0))
  (dotimes (i #x800) (mem-write 8 (+ +memcard+ i) 0))
  nil)

(defun pad-set (port bits)
  "update active-low Neo Geo controller state from abstract HID pad bits"
  (declare (type u8 port) (type u16 bits))
  ;; Map abstract pad bits (0=Up 1=Down 2=Left 3=Right 4=A 5=B 6=X/C 7=Y/D 8=Start 9=Select)
  (let ((cnt (logxor #xFF (logand bits #xFF)))
        (st (ldb (byte 1 8) bits))
        (sel (ldb (byte 1 9) bits)))
    (declare (type u8 cnt st sel))
    (if (= port 0)
        (setq *p1-cnt* cnt
              *status-b* (logior (logand *status-b* #xFC)
                                 (logxor 1 st)
                                 (ash (logxor 1 sel) 1)))
        (setq *p2-cnt* cnt
              *status-b* (logior (logand *status-b* #xF3)
                                 (ash (logxor 1 st) 2)
                                 (ash (logxor 1 sel) 3)))))
  nil)

;;; ---- the 68000's bus -------------------------------------------------------------------------------

(defun prom-bank-write (v)
  "2FFFF0h-2FFFFFh written with V: the MiB that 200000h shows; the recompiler's blocks go with the old one"
  (declare (type u8 v))
  (let ((nb (logand v 7)))
    (declare (type u8 nb))
    (when (/= nb *prom-bank*)
      (setq *prom-bank* nb *code-overflow* 1)))
  nil)

(defun open-bus (bytes)
  "BYTES where nothing answers: each counted -> FFh in each"
  (declare (type u32 bytes))
  (setq *unmapped* (+ *unmapped* bytes))
  (ldb (byte (* 8 bytes) 0) #xFFFF))

;; The bus has 16 data lines and no address bit 0. The 68000 drives a byte on both halves of it, and the LSPC latches the
;; word. The system latch is addressed by bits 4-0 alone, its value on the data lines counts for nothing.
(defbusmap ng (:bits 24 :sizes (8 16) :order :be :aligned :even
               :default (:read (open-bus bytes) :write (open-bus bytes) :peek 0)
               :peek (8 16 (16 isa.m68k::m68k-bus-peek16))
               :for ((isa.m68k::m68k-bus :sizes (8 16 32) :width 16 :after (ng-cycles +bus-clocks+))))
  (vectors   #x000000 #x000080 :rom +bios+ :when (and (= *bios-vectors* 1) (> *bios-size* 0)))
  (prom      #x000000 #x100000 :rom +prom+ :wraps *prom-size* :when (> *prom-size* 0))
  (ram       #x100000 #x100000 :ram +ram+ :mirror #x10000 :after-write (code-line-check (logior #x100000 off)))
  (bank      #x200000 #x100000 :rom +prom+ :from (+ #x100000 (* *prom-bank* #x100000)) :wraps *prom-size* :when (> *prom-size* 0))
  (bank-reg  #x2FFFF0 #x000010 :width 8 :write (prom-bank-write v))
  (no-prom   #x000000 #x300000 :read #xFFFF :quiet t :write :ignored)
  (p1-cnt    #x300000 #x020000 :lane (0 2) :value *p1-cnt* :access :ro)
  (dipsw     #x300000 #x020000 :lane (1 2) :value *dipsw* :access :ro)
  (watchdog  #x300000 #x020000 :width 8 :write (setq *watchdog-frames* 0 *watchdog-kicks* (+ *watchdog-kicks* 1)))
  (sound     #x320000 #x020000 :lane (0 2) :value *sound-reply* :write (z80-send-command v) :before-read (z80-catch-up))
  (status-a  #x320000 #x020000 :width 8 :read #xFF :quiet t :write :ignored) ; the coins and the service button: none pressed
  (p2-cnt    #x340000 #x040000 :lane (0 2) :value *p2-cnt* :access :ro)
  (status-b  #x380000 #x020000 :lane (0 2) :read (logior *status-b* #x30) :quiet t :when (= *aes-mode* 1)) ; no memory card
  (status-bm #x380000 #x020000 :lane (0 2) :read (logior *status-b* #xB0) :quiet t) ; bit 7: an MVS
  (noshadow  (:decode #xFE001F #x3A0001) :write (setq *shadow-mode* 0))
  (shadow    (:decode #xFE001F #x3A0011) :write (setq *shadow-mode* 1))
  (swpbios   (:decode #xFE001F #x3A0003) :write (setq *bios-vectors* 1 *code-overflow* 1)
             :when (and (> *bios-size* 0) (/= *bios-vectors* 1)))
  (swprom    (:decode #xFE001F #x3A0013) :write (setq *bios-vectors* 0 *code-overflow* 1) :when (/= *bios-vectors* 0))
  (brdfix    (:decode #xFE001F #x3A000B) :write (setq *use-brd-fix* 1))
  (crtfix    (:decode #xFE001F #x3A001B) :write (setq *use-brd-fix* 0))
  (sramlock  (:decode #xFE001F #x3A000D) :write (setq *sram-unlocked* 0))
  (sramopen  (:decode #xFE001F #x3A001D) :write (setq *sram-unlocked* 1))
  (palbank1  (:decode #xFE001F #x3A000F) :write (setq *pal-bank* 1))
  (palbank0  (:decode #xFE001F #x3A001F) :write (setq *pal-bank* 0))
  (outputs   #x340000 #x080000 :width 8 :read #xFF :quiet t :write :ignored) ; the pads' outputs, the LEDs, the clock: nothing here
  (lspc-byte #x3C0000 #x040000 :sizes (8) :write (lspc-write16 (logand off #xE) (* v #x101)))
  (lspc      #x3C0000 #x040000 :width 16 :part t :read (lspc-read16 (logand off #xE)) :write (lspc-write16 (logand off #xE) v))
  (palette   #x400000 #x400000 :mirror #x2000 :width 16 :part t :quiet t
             :read (pal-read16 (ash off -1)) :write (pal-write16 (ash off -1) v))
  (memcard   #x800000 #x400000 :lane (1 2) :ram +memcard+ :mirror #x800)
  (no-card   #x800000 #x400000 :width 8 :read #xFF :quiet t :write :ignored)
  (bios      #xC00000 #x100000 :rom +bios+ :mirror #x20000 :wraps *bios-size* :when (> *bios-size* 0))
  (no-bios   #xC00000 #x100000 :read #xFFFF :quiet t :write :ignored)
  (sram      #xD00000 #x100000 :ram +sram+ :mirror #x10000 :when (= *sram-unlocked* 1))
  (sram-ro   #xD00000 #x100000 :rom +sram+ :mirror #x10000)
  (sram-lock #xD00000 #x100000 :write :ignored))

(defun m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec) (ignore level ivec))
  +ivec-autovector+)
