;;;; mem.lisp - the Mega Drive's memory map under the 68000: the cartridge, the Z80's window, the I/O, TMSS, the VDP, the work RAM; the bus's cycles.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [GENSOFT] "Memory map", [PLUTIEDEV] "Memory map". The 68000's 24-bit
;;;; space:
;;;;
;;;;   000000h-3FFFFFh  the cartridge: its ROM (cart.lisp), its battery RAM
;;;;                    over its header's range while A130F1h's bit 0 maps it
;;;;   A00000h-A0FFFFh  the Z80's space: its 8 KiB of RAM (and its mirror) at
;;;;                    0000h-3FFFh, the YM2612 at 4000h-5FFFh (ym.lisp), the
;;;;                    bank register at 6000h, the PSG at 7F11h
;;;;   A10000h-A1001Fh  the I/O chip (io.lisp)
;;;;   A11000h          the memory mode (written: nothing here)
;;;;   A11100h          the Z80's bus request: written bit 8 (a byte's bit
;;;;                    0) 1 asks for the bus; read, bit 8 is 0 while the
;;;;                    68000 has it
;;;;   A11200h          the Z80's reset: written bit 8 0 holds the Z80 in
;;;;                    reset, 1 lets it run
;;;;   A130F1h          the battery RAM's control: bit 0 maps it, bit 1
;;;;                    protects it from writes
;;;;   A14000h          TMSS: the long "SEGA" lets the VDP be used on a
;;;;                    console of version 1 or later
;;;;   C00000h-DFFFFFh  the VDP (vdp.lisp) where the address's bits 18-16 and
;;;;                    7-5 are 0: its ports at 0, 4, 8 (each twice), the PSG
;;;;                    at 11h-17h
;;;;   E00000h-FFFFFFh  the work RAM, 64 KiB, mirrored
;;;;
;;;; The 68000 reaches the Z80's space when it has the Z80's bus; a word
;;;; read there gives the byte twice, a word write writes its high byte
;;;; [GPGX] *(unverified)*. The Z80 is not described (docs/processors.md):
;;;; it never runs, so its RAM keeps what the 68000 wrote, and the bus is the
;;;; 68000's whenever it asks for it (this description's choice; the
;;;; console grants it when the Z80 releases it). A Z80 let out of reset with
;;;; its bus free would run: the run says once that it does not.
;;;;
;;;; A console with TMSS (version 1 or later) locks the VDP until "SEGA" is
;;;; written; this machine is a version 0 console, without TMSS (a choice:
;;;; io.lisp's version register), and A14000h's long is kept and does
;;;; nothing. Where nothing answers (400000h-9FFFFFh, the gaps of the I/O and
;;;; control areas, the VDP's unused addresses) a read gives 0 and a write
;;;; does nothing, both counted and the first said; the console's 68000 sees
;;;; its own bus there, or locks up (not described).
;;;;
;;;; Time (sched.lisp): each of the 68000's bus cycles is 28 master clocks,
;;;; which pass before its access, the events due by then run first; a
;;;; 32-bit access is two cycles, its high word first, as the 68000 makes
;;;; them on its 16-bit bus. A DMA's reads (vdp.lisp) take no cycle of the
;;;; 68000's: it is held for the DMA's own time.

(in-package :sys.md)

(declaim (type u8 *z80-busreq* *z80-reset* *said-z80* *said-unmapped*)
         (type u32 *tmss*)
         (type u64 *unmapped*))
(defparameter *z80-busreq* 0)           ; 1: the 68000 asked for the Z80's bus
(defparameter *z80-reset* 1)            ; 1: the Z80 is held in reset
(defparameter *said-z80* 0)
(defparameter *said-unmapped* 0)
;; work RAM: FF0000h, and FFFF0000h by a short absolute address
(define-code-watch :base #xFF0000 :bytes #x10000 :views (0 #xFF000000))
(defparameter *tmss* 0)                 ; A14000h's long
(defparameter *unmapped* 0)             ; accesses where nothing answers

(defun unmapped (a n)
  "an access at A where nothing answers: counted as N, the first said -> 0"
  (declare (type u32 a n))
  (setq *unmapped* (+ *unmapped* n))
  (when (= *said-unmapped* 0)
    (setq *said-unmapped* 1)
    (say 1 "md: nothing answers at " (hex a 6) " (pc " (hex (m68k-pc *cpu*) 6) "): reads 0 and writes nothing, counted"))
  0)

(defun z80-check ()
  "reset the Z80 when reset is asserted; catch up before state transitions"
  (when (= *z80-reset* 1)
    (z80-reset *z80*)
    (setq *z80-bank* 0))
  nil)

(defun z80-busreq-write (v)
  "A11100h's byte written: bit 0 asks for the Z80's bus"
  (declare (type u8 v))
  (setq *z80-busreq* (logand v 1))
  (z80-check))

(defun z80-reset-write (v)
  "A11200h's byte written: bit 0 clear holds the Z80 in reset"
  (declare (type u8 v))
  (setq *z80-reset* (logxor (logand v 1) 1))
  (z80-check))

;;; ---- the map ------------------------------------------------------------------------------------------

;; the Z80's space as the 68000 sees it, twice in 64 KiB: 8 data lines
(defbusmap zspace (:bits 16 :sizes (8) :default (:read (unmapped (logior #xA00000 a) 1) :write (unmapped (logior #xA00000 a) 1)))
  (zram     #x0000 #x4000 :count 2 :stride #x8000 :ram +zram+ :mirror #x2000)
  (ym       #x4000 #x2000 :count 2 :stride #x8000 :mirror 4 :read (ym-read off) :write (ym-write off v))
  (bank     #x6000 #x0100 :count 2 :stride #x8000 :write (z80-bank-write v))
  (psg      (:decode #x7FF9 #x7F11) :write (psg-write v)))

;; the Z80's bus request and reset, on the high half of the 68000's data lines
(defbusmap zctl (:bits 12 :sizes (8) :open 0)
  (busreq   #x100 #x100 :lane (0 2) :read (logxor *z80-busreq* 1) :write (z80-busreq-write v))
  (reset    #x200 #x100 :lane (0 2) :write (z80-reset-write v)))

;; The bus has 16 data lines and no address bit 0. The 68000 drives a byte on both halves of it: the VDP takes the word. On the
;; Z80's side and in the I/O chip a word read gives the one byte twice. The cartridge's battery RAM is a chip on the odd bytes,
;; on the even ones, or two of them, where its header says
(defbusmap md (:bits 24 :sizes (8 16) :order :be :aligned :even
               :default (:read (unmapped a 1) :write (unmapped a bytes) :peek 0)
               :peek (8 16 (16 isa.m68k::m68k-bus-peek16))
               :for ((isa.m68k::m68k-bus :sizes (8 16 32) :width 16 :before (md-cycles +bus-clocks+))))
  (sram-wp    #x000000 #x400000 :write :ignored :when (= *sram-wp* 1))
  (sram-odd   #x000000 #x400000 :lane (1 2) :window (*sram-start* (- (+ *sram-end* 1) *sram-start*)) :ram +sram+ :limit *sram-size*
              :when (and (= *sram-on* 1) (= *sram-kind* 1)) :after-write (setq *cart-dirty* 1))
  (sram-even  #x000000 #x400000 :lane (0 2) :window (*sram-start* (- (+ *sram-end* 1) *sram-start*)) :ram +sram+ :limit *sram-size*
              :when (and (= *sram-on* 1) (= *sram-kind* 2)) :after-write (setq *cart-dirty* 1))
  (sram-word  #x000000 #x400000 :window (*sram-start* (- (+ *sram-end* 1) *sram-start*)) :ram +sram+ :limit *sram-size*
              :when (and (= *sram-on* 1) (= *sram-kind* 3)) :after-write (setq *cart-dirty* 1))
  (rom        #x000000 #x400000 :rom +rom+ :limit *rom-size*)
  (no-rom     #x000000 #x400000 :width 8 :read #xFF :quiet t :write :ignored)
  (zbyte      #xA00000 #x010000 :sizes (8) :before (z80-catch-up) :read (zspace-read8 off) :write (zspace-write8 off v))
  (zword      #xA00000 #x010000 :sizes (16) :before (z80-catch-up)
              :read (* #x101 (zspace-read8 off)) :write (zspace-write8 off (ldb (byte 8 8) v)))
  (io-byte    #xA10000 #x000020 :sizes (8) :read (io-read8 a) :write (io-write8 a v))
  (io-word    #xA10000 #x000020 :sizes (16) :read (* #x101 (io-read8 a)) :write (io-write8 (+ a 1) (ldb (byte 8 0) v)))
  (zctl-byte  #xA11000 #x001000 :sizes (8) :before (z80-catch-up) :read (zctl-read8 off) :write (zctl-write8 off v))
  (zctl-word  #xA11000 #x001000 :sizes (16) :before (z80-catch-up)
              :read (ash (zctl-read8 off) 8) :write (zctl-write8 off (ldb (byte 8 8) v)))
  (sram-ctl   #xA130F0 2 :lane (1 2) :write (setq *sram-on* (logand v 1) *sram-wp* (ldb (byte 1 1) v)))
  (cart-regs  #xA13000 #x000100 :width 8 :write :ignored) ; a cartridge's own registers: none described
  (tmss       #xA14000 4 :value *tmss* :width 32 :part t :access :wo)
  (data-byte  (:decode #xE700FC #xC00000) :sizes (8) :write (vdp-data-write (* v #x101)))
  (data       (:decode #xE700FC #xC00000) :width 16 :part t :read (vdp-data-read) :write (vdp-data-write v))
  (ctrl-byte  (:decode #xE700FC #xC00004) :sizes (8) :write (vdp-ctrl-write (* v #x101)))
  (ctrl       (:decode #xE700FC #xC00004) :width 16 :part t :read (vdp-status-read) :write (vdp-ctrl-write v))
  (hv         (:decode #xE700F8 #xC00008) :width 16 :part t :read (vdp-hv-read))
  (psg        (:decode #xE700F9 #xC00011) :write (psg-write v))
  (psg-even   (:decode #xE700F9 #xC00010) :width 8 :write :ignored)
  (vdp-test   (:decode #xE700FD #xC0001C) :write :ignored)
  (vdp-none   #xC00000 #x200000 :write (unmapped a 1))
  (ram        #xE00000 #x200000 :ram +ram+ :mirror #x10000 :after-write (code-line-check (logior #xFF0000 off))))

(defun md-dma-read16 (a)
  "a DMA's read of the 68000's bus at A: no cycle of the 68000's"
  (declare (type u32 a))
  (md-read16 (logand a #xFFFFFE)))

(defun m68k-bus-iack (level ivec)
  "the 68000's acknowledge of LEVEL: the VDP's pending flag cleared; every level is autovectored (the VDP's
   interrupts' vectors are 70h and 78h) [GENSOFT] *(unverified)*"
  (declare (type (unsigned-byte 8) level) (type (unsigned-byte 16) ivec) (ignore ivec))
  (md-cycles +bus-clocks+)
  (vdp-iack level)
  +ivec-autovector+)
