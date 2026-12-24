;;;; bus.lisp - the ARM9's memory map: its TCMs, main memory, the shared work RAM, the registers, the palettes, VRAM, the OAM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Every load, store and fetch of the ARM9 comes here (the a32-bus switch,
;;;; src/isa/a32/bus.lisp: ARM-BUS-READ8 .. ARM-BUS-WRITE64 defined again).
;;;; The map is GBATEK's "DS Memory Map" *(unverified)*, as [SCARLETNX-NDS]
;;;; src/nds/board/memory.c has it:
;;;;
;;;;   00000000h  the ITCM, 32 KiB through its virtual size (CP15 c9,c1,1), when
;;;;              CP15's control bit 18 has it on
;;;;   any        the DTCM, 16 KiB through its virtual size from its base (CP15
;;;;              c9,c1,0), when control bit 16 has it on; the ITCM before it
;;;;   02000000h  main memory, 4 MiB, mirrored to 02FFFFFFh
;;;;   03000000h  the shared work RAM as WRAMCNT gives the ARM9 its share: 32 KiB
;;;;              (0), the second 16 KiB (1), the first (2), none (3), mirrored
;;;;   04000000h  the registers (io.lisp)
;;;;   05000000h  the palettes, 2 KiB, mirrored
;;;;   06000000h  VRAM as the banks are mapped (vram.lisp)
;;;;   07000000h  the OAM, 2 KiB, mirrored
;;;;   FFFF0000h  the BIOS: no image is read (the HLE BIOS is not code), its data reads 0
;;;;   08000000h  the GBA slot, to 0AFFFFFFh: --gba-card's cartridge, else empty (gbaslot.lisp)
;;;;
;;;; and nothing elsewhere: a read gives 0, a write
;;;; is lost. The ARM946E-S's bus has no unaligned access: a halfword's or a
;;;; word's address drops its low bits here (the rotation of an unaligned LDR
;;;; is the CPU's, the model's). The ARM9's 8-bit writes to the palettes,
;;;; VRAM and the OAM are lost, GBATEK *(unverified)*. The TCMs are the
;;;; processor's own: a DMA channel is on the bus and does not see them
;;;; (DMA-READ, DMA-WRITE: below main memory nothing, under the DTCM what is
;;;; there), as [SCARLETNX-NDS] src/nds/board/dma.c has it.

(in-package :sys.nds)

;;; ---- CP15's registers the map reads (cpu.lisp writes them) -------------------------------------------

(declaim (type u32 *cp15-control* *cp15-dtcm* *cp15-itcm* *wramcnt*))
(defparameter *cp15-control* #x00012078) ; the reset value, GBATEK *(unverified)*; boot.lisp sets the firmware's
(defparameter *cp15-dtcm* 0)
(defparameter *cp15-itcm* 0)
(defparameter *wramcnt* 3)

;; a TCM's bytes from BASE: its virtual size, to the last address
(defmacro tcm-bytes (reg base) `(min (ash #x200 (ldb (byte 5 1) ,reg)) (- #x100000000 ,base)))
(defmacro dtcm-base () '(logand *cp15-dtcm* #xFFFFF000))

(declaim (type u16 *exmemcnt*))
(defparameter *exmemcnt* #xE880)         ; EXMEMCNT (io.lisp): bit 7 the GBA slot the ARM7's, bit 11 the card's
(declaim (type u8 *exmemcnt7*))
(defparameter *exmemcnt7* 0)             ; the ARM7's own low 7 bits of it (io7.lisp): its GBA slot's wait times

(defmacro card-cpu ()
  "the CPU that has the card slot: with an ARM7 that runs its program, as EXMEMCNT's bit 11 says; else the ARM9"
  '(if (and (= *arm7-lle* 1) (logbitp 11 *exmemcnt*)) 1 0))

;; the GBA slot (08000000h-0AFFFFFFh), of the CPU that EXMEMCNT's bit 7 gives it to: it reads 0 for the other ([MELONDS]'s
;; GBACartSlot, its NDS::ARM9Read and ARM7Read). Its ROM's bus is of halfwords and gives the cartridge's image
;; (gbaslot.lisp); past its end, and with the slot empty, the bus keeps the address: A >> 1 ORed with what decays on the
;; bus at the ROM's wait time, bits 2-3 of the CPU's own EXMEMCNT (melonDS's SetGBASlotTimings). Its save memory's is of
;; bytes, from A up, as [MELONDS] does, FFh where there is none
(defmacro slot-of (cpu) `(= (ldb (byte 1 7) *exmemcnt*) ,cpu))
(defun slot-decay (exmemcnt)
  (declare (type u16 exmemcnt))
  (case (ldb (byte 2 2) exmemcnt) (0 #xFE08) (3 #xFFFF) (t 0)))

;;; ---- code for the recompiler's blocks (src/rec/a32x86.lisp, src/sys/gbads/cpu.lisp) ---------------------
;;; A block holds the ARM9's code from main memory's first mirror (02000000h-023FFFFFh) and the ITCM's first one
;;; (0-7FFFh, CP15 turning it on), but where the DTCM lies over it; code anywhere else (a mirror, the shared work
;;; RAM WRAMCNT moves, VRAM, the DTCM) is interpreted. The lines of code (src/sys/gbads/board.lisp) are main
;;; memory's 4-byte lines, then the ITCM's, by the store's address (MAIN-LINE, ITCM-LINE): a store to one, by either
;;; CPU, a DMA or the HLE ARM7, drops the blocks that hold its code; a change of CP15's TCMs (cpu.lisp) drops
;;; every block. The ARM9's clock of a block's instructions is two a cycle (src/sys/gbads/cpu.lisp's INSN-CLOCK).

(defconstant +code-main-lines+ (ash +main-size+ (- +code-line-shift+)))
(eval-when (:compile-toplevel :load-toplevel :execute)
  (unless (= +code-lines+ (+ +code-main-lines+ (ash +itcm-size+ (- +code-line-shift+))))
    (error "+CODE-LINES+ (base.lisp) is ~D: main memory's and the ITCM's ~D-byte lines are ~D" +code-lines+
           (ash 1 +code-line-shift+) (+ +code-main-lines+ (ash +itcm-size+ (- +code-line-shift+))))))

(defmacro main-line (off) `(ash ,off (- +code-line-shift+)))
(defmacro itcm-line (off) `(+ +code-main-lines+ (ash ,off (- +code-line-shift+))))

;;; ---- the bus without the TCMs: the ARM9's, its DMA's, and what the HLE ARM7 reads and writes ----------

(defbusmap board-bus (:bits 32 :order :le :sizes (8 16 32) :aligned t :open 0 :flat (board-memory-at 0))
  (main           #x02000000 #x1000000 :mirror #x400000 :ram +main-base+ :before-write (code-store (main-line off)))
  (wram           #x03000000 #x1000000 :when (= *wramcnt* 0) :mirror #x8000 :ram +wram-base+)
  (wram-second    #x03000000 #x1000000 :when (= *wramcnt* 1) :mirror #x4000 :ram (+ +wram-base+ #x4000))
  (wram-first     #x03000000 #x1000000 :when (= *wramcnt* 2) :mirror #x4000 :ram +wram-base+)
  (registers      #x04000000 #x1000000 :read (io-read (* 8 bytes) a) :write (io-write (* 8 bytes) a v))
  (no-byte-writes #x05000000 #x3000000 :access :wo :sizes (8) :write :ignored)
  (palettes       #x05000000 #x1000000 :mirror #x800 :ram +pal-base+ :before-write (picture-changed +changed-pal+))
  ;; VRAM's spaces: which bank a page of one shows is a table's (vram.lisp)
  (bg-a           #x06000000 #x200000 :mirror #x80000 :read (nds-vram-read (* 8 bytes) +vram-bga+ off)
                  :before-write (vram-changed +vram-bga+ off) :write (nds-vram-write (* 8 bytes) +vram-bga+ off v))
  (bg-b           #x06200000 #x200000 :mirror #x20000 :read (nds-vram-read (* 8 bytes) +vram-bgb+ off)
                  :before-write (vram-changed +vram-bgb+ off) :write (nds-vram-write (* 8 bytes) +vram-bgb+ off v))
  (obj-a          #x06400000 #x200000 :mirror #x40000 :read (nds-vram-read (* 8 bytes) +vram-obja+ off)
                  :before-write (vram-changed +vram-obja+ off) :write (nds-vram-write (* 8 bytes) +vram-obja+ off v))
  (obj-b          #x06600000 #x200000 :mirror #x20000 :read (nds-vram-read (* 8 bytes) +vram-objb+ off)
                  :before-write (vram-changed +vram-objb+ off) :write (nds-vram-write (* 8 bytes) +vram-objb+ off v))
  (lcdc           #x06800000 #x800000 :mirror #x100000 :read (nds-vram-read (* 8 bytes) +vram-lcdc+ off)
                  :before-write (vram-changed +vram-lcdc+ off) :write (nds-vram-write (* 8 bytes) +vram-lcdc+ off v))
  (oam            #x07000000 #x1000000 :mirror #x800 :ram +oam-base+ :before-write (picture-changed +changed-oam+))
  (gba-rom        #x08000000 #x2000000 :when (slot-of 0) :width 16 :part :read :read (gba-rom-half off (slot-decay *exmemcnt*)))
  ;; the cartridge says that it was written: no byte reaches it ([MELONDS]'s NDS::ARM9Write8)
  (gba-rom-lost   #x08000000 #x2000000 :when (slot-of 0) :sizes (16 32) :write (gba-card-write a (ldb (byte 8 0) v)))
  (gba-save       #x0A000000 #x1000000 :when (slot-of 0) :width 8 :read (gba-save-read a) :write (gba-card-write a v)))

(defun dma-read (width a)
  "WIDTH (8, 16, 32) bits at A as a DMA channel or the HLE ARM7 reads them, A aligned to the width"
  (declare (type u8 width) (type u32 a))
  (case width (8 (board-bus-read8 a)) (16 (board-bus-read16 a)) (t (board-bus-read32 a))))

(defun dma-write (width a v)
  (declare (type u8 width) (type u32 a v))
  (case width
    (8 (board-bus-write8 a (logand v #xFF)))
    (16 (board-bus-write16 a (logand v #xFFFF)))
    (t (board-bus-write32 a v)))
  nil)

;;; ---- the ARM9's accesses: its TCMs lie over the bus ---------------------------------------------------

(defbusmap arm9 (:bits 32 :order :le :sizes (8 16 32) :aligned t :flat (tcm-at 0)
                 :default (:read (dma-read (* 8 bytes) a) :write (dma-write (* 8 bytes) a v)))
  (itcm  0          #x100000000 :when (logbitp 18 *cp15-control*) :window (0 (tcm-bytes *cp15-itcm* 0))
         :mirror #x8000 :ram +itcm-store+ :before-write (code-store (itcm-line off)))
  (dtcm  0          #x100000000 :when (logbitp 16 *cp15-control*) :window ((dtcm-base) (tcm-bytes *cp15-dtcm* (dtcm-base)))
         :mirror #x4000 :ram +dtcm-store+)
  ;; an image that is there is read; the HLE's services are no code
  (bios9 #xFFFF0000 #x1000 :when (build-case (:services nil) (t t)) :rom +bios9-store+))

(defun bus-read (width a)
  "WIDTH (8, 16, 32) bits at A as the ARM9 reads them, A aligned to the width"
  (declare (type u8 width) (type u32 a))
  (case width (8 (arm9-read8 a)) (16 (arm9-read16 a)) (t (arm9-read32 a))))

(defun peek (width a)
  "a read for a stop's report (src/sys/gbads/cpu.lisp): the ARM9's, as BUS-READ gives it"
  (declare (type u8 width) (type u32 a))
  (bus-read width a))

(defun code-line (a)
  "the line of code the ARM9 fetches at A from, +CODE-LINES+ for none: by the store's address, main memory's or the ITCM's"
  (declare (type u32 a))
  (let* ((t0 (tcm-at a)) (g (if (= t0 0) (board-memory-at a) t0)))
    (declare (type u32 t0 g))
    (cond ((and (>= g +main-base+) (< g (+ +main-base+ +main-size+))) (main-line (- g +main-base+)))
          ((and (>= g +itcm-store+) (< g (+ +itcm-store+ +itcm-size+))) (itcm-line (- g +itcm-store+)))
          (t +code-lines+))))

(defun code-line-address (ln)
  "line LN's first byte where a block reads it: main memory's first mirror, the ITCM's"
  (declare (type u32 ln))
  (if (< ln +code-main-lines+)
      (+ +main-base+ (ash ln +code-line-shift+))
      (ash (- ln +code-main-lines+) +code-line-shift+)))

(defun code-block-p (a)
  "may a block hold the ARM9's instruction at A? Where its line has it: the ITCM's first mirror, main memory's first
   mirror where no TCM lies (above)"
  (declare (type u32 a))
  (let ((ln (code-line a)))
    (and (< ln +code-lines+) (= (code-line-address ln) (logand a (- (ash 1 +code-line-shift+)))))))

(defun fetch-cycles (pc n bytes)
  "the cycles N instructions of the ARM9 take, two a cycle from *HALF* (INSN-CLOCK)"
  (declare (type u32 pc n bytes) (ignore pc bytes))
  (ash (+ *half* n) -1))

(defun fetch-take (pc n bytes)
  "the cycles of FETCH-CYCLES taken, as N steps' INSN-CLOCK would"
  (declare (type u32 pc n bytes) (ignore pc bytes))
  (let ((h (+ *half* n)))
    (declare (type u32 h))
    (setq *cycles* (+ *cycles* (ash h -1)) *half* (logand h 1)))
  nil)

;; --watch: a write to the word watched (cpu.lisp says it, with the pc)
(declaim (notinline watch-say))
(defun watch-say (width a v) (declare (type u8 width) (type u32 a v) (ignore width a v)) nil)

(defun bus-write (width a v)
  "WIDTH bits of V at A as the ARM9 writes them"
  (declare (type u8 width) (type u32 a v))
  (when (and (/= *opt-watch* 0) (= (logand a #xFFFFFFFC) (logand *opt-watch* #xFFFFFFFC)))
    (watch-say width a v))
  (case width
    (8 (arm9-write8 a (logand v #xFF)))
    (16 (arm9-write16 a (logand v #xFFFF)))
    (t (arm9-write32 a v)))
  nil)
