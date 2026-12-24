;;;; mem.lisp - NEC PC-FX 32-bit V810 memory map, separate I/O port space, 7-source priority ICU,
;;;;            programmable Timer, Joypad ports and XSPE_V810_BUS hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; V810 Memory space (LD.*/ST.*/fetch):
;;;;   00000000h..001FFFFFh  2 MiB Main Work RAM
;;;;   E0000000h..E000FFFFh  32 KiB Internal Backup RAM (even bytes, write-gated by I/O 0xC80 bit 0)
;;;;   FFF00000h..FFFFFFFFh  1 MiB BIOS ROM (vectors at FFFFFE00h..FFFFFFF0h)
;;;;
;;;; V810 I/O space (IN.*/OUT.*, M/IO# low):
;;;;   0000h..00FFh          Joypad Ports 0 (0x000/0x040) & 1 (0x080/0x0C0)
;;;;   0300h..03FFh          HuC6261 VCE (0x300 AR/Status, 0x304 Data)
;;;;   0400h..04FFh          HuC6270 VDC-A (0x400 AR/SR, 0x404 Data)
;;;;   0500h..05FFh          HuC6270 VDC-B (0x500 AR/SR, 0x504 Data)
;;;;   0600h..06FFh          HuC6272 KING (0x600 AR/SR, 0x604 Data)
;;;;   0700h..07FFh          HuC6271 RAINBOW (0x700 AR/SR, 0x704 Data)
;;;;   0800h..08FFh          HuC6230 SoundBox (PSG + ADPCM registers)
;;;;   0C80h                 Backup RAM write-enable control (bit 0=internal, bit 1=external)
;;;;   0E00h..0EFFh          Interrupt Controller (0xE00 mask, 0xE40 prio 0..3, 0xE80 prio 4..6)
;;;;   0F00h..0FFFh          Programmable Timer (0xF00 ctrl, 0xF80 period, 0xFC0 counter)

(in-package :sys.pcfx)

(declaim (type u16 *icu-mask* *icu-prio0* *icu-prio1* *icu-pending*
                   *timer-ctrl* *timer-period* *timer-counter* *bram-ctrl*
                   *pad0-ctrl* *pad1-ctrl*)
         (type u32 *timer-prescale* *pad0-data* *pad1-data*)
         (type u64 *pcfx-unmapped*))

;; ICU sources (bits 6..0): 0=RAINBOW, 1=Timer, 2=VDC-B, 3=Pad, 4=KING, 5=VDC-A, 6=Ext
(defparameter *icu-mask* #x007F)        ; 1 = masked/disabled (all masked on reset)
(defparameter *icu-prio0* 0)            ; 3-bit priorities for sources 0..3
(defparameter *icu-prio1* 0)            ; 3-bit priorities for sources 4..6
(defparameter *icu-pending* 0)          ; latched active source bits (bits 6..0)

(defparameter *timer-ctrl* 0)           ; bit0=enable, bit1=irq-enable, bit2=irq-pending
(defparameter *timer-period* 0)
(defparameter *timer-counter* 0)
(defparameter *timer-prescale* 0)
(defparameter *bram-ctrl* 0)

(defparameter *pad0-ctrl* 0)
(defparameter *pad1-ctrl* 0)
(defparameter *pad0-data* #xF0000000)   ; standard 6-button FX-PAD signature, no buttons pressed
(defparameter *pad1-data* #xF0000000)
(defparameter *pcfx-unmapped* 0)

(defun mem-reset ()
  (setq *icu-mask* #x007F *icu-prio0* 0 *icu-prio1* 0 *icu-pending* 0
        *timer-ctrl* 0 *timer-period* 0 *timer-counter* 0 *timer-prescale* 0
        *bram-ctrl* 0 *pad0-ctrl* 0 *pad1-ctrl* 0
        *pad0-data* #xF0000000 *pad1-data* #xF0000000
        *pcfx-unmapped* 0)
  nil)

(defun pcfx-update-irq ()
  "Recompute pending ICU source lines from VDC-A (bit 5), VDC-B (bit 2) and Timer (bit 1)."
  (let ((pend 0))
    (declare (type u16 pend))
    (when (/= (logand *timer-ctrl* 4) 0) (setq pend (logior pend #x02)))
    (when (/= (aref *vdc-irq-line* 1) 0) (setq pend (logior pend #x04)))
    (when (/= (aref *vdc-irq-line* 0) 0) (setq pend (logior pend #x20)))
    (setq *icu-pending* pend))
  nil)

(defun icu-source-prio (src)
  "Return 3-bit ICU priority (0..7) for source SRC (0..6)."
  (declare (type u8 src))
  (if (< src 4)
      (ldb (byte 3 (* src 3)) *icu-prio0*)
      (ldb (byte 3 (* (- src 4) 3)) *icu-prio1*)))

(defun pcfx-pending-irq-level ()
  "Return highest unmasked pending V810 IRQ level (9..15), or 0 if none."
  (let ((active (logand *icu-pending* (logxor #x7F (logand *icu-mask* #x7F))))
        (best 0))
    (declare (type u16 active) (type u8 best))
    (when (/= active 0)
      (dotimes (s 7)
        (when (/= (logand active (ash 1 s)) 0)
          (let ((p (icu-source-prio s)))
            (declare (type u8 p))
            (when (and (> p 0) (> (+ 8 p) best))
              (setq best (+ 8 p)))))))
    best))

(defun pcfx-tick-cycles (n)
  "Advance PC-FX master timing by N V810 cycles (1.43 MHz Timer + 262-line NTSC dual-VDC/VCE)."
  (declare (type u32 n))
  (setq *cycles* (+ *cycles* n))
  ;; Programmable Timer: ticks down every 15 V810 cycles (21.47727 MHz / 15 = 1.4318 MHz)
  (when (/= (logand *timer-ctrl* 1) 0)
    (setq *timer-prescale* (+ *timer-prescale* n))
    (loop while (>= *timer-prescale* 15) do
      (setq *timer-prescale* (- *timer-prescale* 15))
      (if (<= *timer-counter* 1)
          (progn
            (setq *timer-counter* (if (= *timer-period* 0) #xFFFF *timer-period*))
            (when (/= (logand *timer-ctrl* 2) 0)
              (setq *timer-ctrl* (logior *timer-ctrl* 4))
              (pcfx-update-irq)))
          (setq *timer-counter* (- *timer-counter* 1)))))
  ;; NTSC scanline timing (1365 cycles/line, 262 lines/frame)
  (setq *line-cyc* (+ *line-cyc* n))
  (loop while (>= *line-cyc* +line-cycles+) do
    (setq *line-cyc* (- *line-cyc* +line-cycles+))
    (when (< *scanline* +screen-h+)
      (dotimes (v 2)
        (when (= (+ *scanline* 64) (logand (vdc-reg v #x06) #x3FF))
          (vdc-raise v #x04 #x04)))
      (vce-render-line *scanline*))
    (setq *scanline* (+ *scanline* 1))
    (cond ((= *scanline* +screen-h+)
           (dotimes (v 2)
             (when (/= (logand (vdc-reg v #x0F) #x10) 0)
               (vdc-run-satb-dma v))
             (vdc-raise v #x20 #x08))
           (setq *frames* (+ *frames* 1) *frame-done* 1)
           (pcfx-frame))
          ((>= *scanline* +lines-per-frame+)
           (setq *scanline* 0))))
  nil)

;;; ---- V810 Memory Map (RAM, Backup RAM, BIOS ROM) --------------------------------------------

(defun pcfx-load-rom-byte (addr val)
  "Write byte VAL into BIOS ROM backing for guest address ADDR in FFF00000h..FFFFFFFFh."
  (declare (type u32 addr) (type u8 val))
  (when (>= addr #xFFF00000)
    (mem-write 8 (+ +bios-base+ (logand addr #xFFFFF)) val))
  nil)

;; The backup RAM is the even bytes alone (an odd one reads FF), written while bit 0 of *BRAM-CTRL* holds.
;; What no line has reads FF and is counted byte by byte.
(defbusmap v810-bus (:bits 32 :sizes (8 16 32) :order :le :open #xFF :peek ((8 pcfx-peek8)))
  (ram      #x00000000 #x00200000 :ram +ram-base+)
  (bios     #xFFF00000 #x00100000 :rom +bios-base+)
  (bios-w   #xFFF00000 #x00100000 :write :ignored :width 8)
  (bram-w   (:decode #xFFFF0001 #xE0000000) :write (mem-write 8 (+ +bram-base+ (ash off -1)) v) :width 8
            :when (logbitp 0 *bram-ctrl*))
  (bram     (:decode #xFFFF0001 #xE0000000) :read (mem-read 8 (+ +bram-base+ (ash off -1))) :write :ignored :width 8 :quiet t)
  (bram-odd #xE0000000 #x00010000 :read #xFF :write :ignored :width 8 :quiet t)
  (none     #x00000000 #x100000000 :read #xFF :write :ignored :width 8 :peek #xFF
            :after (setq *pcfx-unmapped* (+ *pcfx-unmapped* 1))))

(defun pcfx-peek32 (a)
  "Side-effect-free little-endian 32-bit read at 32-bit V810 memory address A."
  (declare (type u32 a))
  (logior (pcfx-peek8 a)
          (ash (pcfx-peek8 (wrap 32 (+ a 1))) 8)
          (ash (pcfx-peek8 (wrap 32 (+ a 2))) 16)
          (ash (pcfx-peek8 (wrap 32 (+ a 3))) 24)))

;;; ---- V810 I/O Port Dispatch (IN.*/OUT.*) ----------------------------------------------------

(defun pcfx-timer-write-ctrl (val)
  "Bit 2 = 0 clears the pending timer IRQ; a rising bit 0 reloads the counter."
  (declare (type u32 val))
  (let ((was-en (logand *timer-ctrl* 1))
        (now-en (logand val 1)))
    (declare (type u16 was-en now-en))
    (setq *timer-ctrl* (logand val #x7))
    (when (and (= was-en 0) (= now-en 1))
      (setq *timer-counter* (if (= *timer-period* 0) #xFFFF *timer-period*)
            *timer-prescale* 0))
    (pcfx-update-irq))
  nil)

;; The ports, by their 16 low bits. An access of any size is one of the register at the port: the value's low part.
(defbusmap pcfx-io (:bits 16 :sizes (8 16 32) :order :le :aligned t
                    :default (:read (progn (setq *pcfx-unmapped* (+ *pcfx-unmapped* 1)) 0)
                              :write (setq *pcfx-unmapped* (+ *pcfx-unmapped* 1))))
  (pad0-ctrl (:decode #xFFFC #x0000) :value *pad0-ctrl* :store-mask #xFFFF)
  (pad0-data (:decode #xFFFC #x0040) :value *pad0-data* :access :ro)
  (pad1-ctrl (:decode #xFFFC #x0080) :value *pad1-ctrl* :store-mask #xFFFF)
  (pad1-data (:decode #xFFFC #x00C0) :value *pad1-data* :access :ro)
  (pads      #x0000 #x100 :read 0 :write :ignored)
  (vce       #x0300 #x100 :read (vce-read16 off) :write (vce-write16 off (logand v #xFFFF)))
  (vdc-a     #x0400 #x100 :read (vdc-read16 0 off) :write (vdc-write16 0 off (logand v #xFFFF)))
  (vdc-b     #x0500 #x100 :read (vdc-read16 1 off) :write (vdc-write16 1 off (logand v #xFFFF)))
  (king      #x0600 #x100 :read (king-read32 off) :write (king-write32 off v))
  (rainbow   #x0700 #x100 :read (rainbow-read16 off) :write (rainbow-write16 off (logand v #xFFFF)))
  (soundbox  #x0800 #x100 :read (soundbox-read8 off) :write (soundbox-write8 off (logand v #xFF)))
  (bram-ctrl (:decode #x0FFC #x0C80) :value *bram-ctrl* :store-mask #x3)
  (icu-mask  #x0E00 #x40 :value *icu-mask* :store-mask #x7F :after-write (pcfx-update-irq))
  (icu-prio0 #x0E40 #x40 :value *icu-prio0* :store-mask #x0FFF :after-write (pcfx-update-irq))
  (icu-prio1 #x0E80 #x40 :value *icu-prio1* :store-mask #x01FF :after-write (pcfx-update-irq))
  (icu-pend  #x0EC0 #x40 :value *icu-pending* :access :ro)
  (icu-pend-w #x0EC0 #x40 :write (pcfx-update-irq))
  (timer-ctrl    #x0F00 #x40 :value *timer-ctrl* :write (pcfx-timer-write-ctrl v))
  (timer-none    #x0F40 #x40 :read 0 :write :ignored)
  (timer-period  #x0F80 #x40 :value *timer-period* :store-mask #xFFFF)
  (timer-counter #x0FC0 #x40 :value *timer-counter* :write :ignored))

;;; ---- XSPE_V810_BUS hooks: the I/O side ------------------------------------------------------

(defun v810-io-read8 (a)
  (declare (type u32 a))
  (let ((w (pcfx-io-read32 (logand a #xFFFFFFFC)))
        (sh (* (logand a 3) 8)))
    (declare (type u32 w) (type u8 sh))
    (logand (ash w (- sh)) #xFF)))

(defun v810-io-read16 (a)
  (declare (type u32 a))
  (pcfx-io-read16 a))

(defun v810-io-read32 (a)
  (declare (type u32 a))
  (pcfx-io-read32 a))

(defun v810-io-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (pcfx-io-write8 a v)
  nil)

(defun v810-io-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (pcfx-io-write16 a v)
  nil)

(defun v810-io-write32 (a v)
  (declare (type u32 a) (type u32 v))
  (pcfx-io-write32 a v)
  nil)
