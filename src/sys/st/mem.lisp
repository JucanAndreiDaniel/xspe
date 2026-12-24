;;;; mem.lisp - Atari ST 24-bit memory map, bus errors, cycle clock and M68K bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 24-bit Atari ST address map:
;;;;   $000000-$000007  reset vectors (ROM overlay on read when TOS ROM loaded)
;;;;   $000000-$3FFFFF  ST RAM (up to *RAM-SIZE*; accesses above *RAM-SIZE* raise Bus Error)
;;;;   $E00000-$E3FFFF  256 KiB TOS 2.x ROM (when loaded at $E00000)
;;;;   $FC0000-$FEFFFF  192 KiB TOS 1.x ROM (when loaded at $FC0000)
;;;;   $FF8001          MMU memory configuration register
;;;;   $FF8200-$FF8263  ST Shifter video registers & palette
;;;;   $FF8800-$FF88FF  YM2149 PSG
;;;;   $FFFA00-$FFFA2F  MC68901 MFP (odd bytes)
;;;;   $FFFC00-$FFFC07  MC6850 IKBD and MIDI ACIAs
;;;;   other            unmapped -> 68000 Bus Error (vector 2)

(in-package :sys.st)

(defun st-cycles (n)
  "advance the ST master clock by N CPU cycles, stepping MFP timers and Shifter scanlines"
  (declare (type u32 n))
  (setq *cycles* (wrap 64 (+ *cycles* n)))
  (mfp-tick n)
  (st-audio-advance n)
  (let ((lc (+ *line-cycle* n)))
    (declare (type u32 lc))
    (loop while (>= lc +cycles-per-line+) do
      (setq lc (- lc +cycles-per-line+))
      (let ((line *scanline*))
        (declare (type u16 line))
        (shifter-render-line line)
        ;; Active scanlines pulse MFP Timer B (event-count mode) on Display Enable end
        (when (and (>= line +first-active-line+)
                   (< line (+ +first-active-line+ +active-lines+)))
          (mfp-timer-b-pulse))
        ;; HBlank interrupt (IPL 2) each scanline
        (setq *hbl-pending* 1)
        (let ((next (+ line 1)))
          (declare (type u16 next))
          (if (>= next +lines-per-frame+)
              (progn
                (setq *scanline* 0
                      *vbl-pending* 1
                      *frames* (wrap 64 (+ *frames* 1))
                      *frame-done* 1)
                (st-frame))
              (setq *scanline* next)))
        (st-update-irq)))
    (setq *line-cycle* lc))
  nil)

(defun st-bus-error (addr write-p)
  "raise a 68000 Bus Error (vector 2) for unmapped address ADDR"
  (declare (type u32 addr) (type u8 write-p))
  (setq *bus-errors* (wrap 64 (+ *bus-errors* 1))
        *unmapped* (wrap 64 (+ *unmapped* 1)))
  (when (= (m68k-exc *cpu*) 0)
    (setf (m68k-faddr *cpu*) addr
          (m68k-exc *cpu*) (if (= write-p 1) isa.m68k::+exc-bus-write+ isa.m68k::+exc-bus-read+)))
  0)

;; the Shifter's two entries, by the access's width
(defun st-shifter-read (off bytes)
  (declare (type u8 off bytes))
  (if (= bytes 1) (shifter-read8 off) (shifter-read16 off)))

(defun st-shifter-write (off bytes v)
  (declare (type u8 off bytes) (type u16 v))
  (if (= bytes 1) (shifter-write8 off v) (shifter-write16 off v)))

;; TOS 1.x lies at FC0000h and TOS 2.x at E00000h (prg.lisp). The devices are a byte wide to a word access,
;; the Shifter's words apart, and what nothing decodes is a Bus Error. A word chooses its line by its first
;; byte (:aligned).
(defbusmap st-map (:bits 24 :sizes (8 16) :order :be :open 0 :aligned t :stop (/= (m68k-exc *cpu*) 0)
                   :peek ((8 st-peek8)))
  (overlay  #x000000 #x000008 :rom +rom+ :when (> *rom-size* 0))
  (ram      #x000000 #x1000000 :ram +ram+ :limit *ram-size*)
  ;; a word is read from a ROM by its first byte, the second may lie one past the image
  (tos1-w   #xFC0000 #x030000 :rom +rom+ :sizes (16) :limit (+ *rom-size* 1) :when (= *rom-base* #x00FC0000))
  (tos2-w   #xE00000 #x040000 :rom +rom+ :sizes (16) :limit (+ *rom-size* 1) :when (= *rom-base* #x00E00000))
  (tos1     #xFC0000 #x030000 :rom +rom+ :limit *rom-size* :when (= *rom-base* #x00FC0000))
  (tos2     #xE00000 #x040000 :rom +rom+ :limit *rom-size* :when (= *rom-base* #x00E00000))
  (memconf  #xFF8001 1 :value *mmu-memconf* :store-mask #x0F :width 8)
  (shift-w  #xFF8200 #x64 :sizes (16) :read st-shifter-read :quiet t)
  (shifter  #xFF8200 #x63 :read st-shifter-read :write st-shifter-write :quiet t)
  (shift-63 #xFF8263 1 :read (shifter-read8 #x63) :write (shifter-write8 #x63 v) :width 8 :quiet t)
  (psg      #xFF8800 #x100 :read (ym-read8 (logand off 3)) :write (ym-write8 (logand off 3) v) :width 8 :quiet t)
  (mfp      (:decode #xFFFFE1 #xFFFA01) :read (mfp-read8 (ash (- a #xFFFA01) -1))
                                        :write (mfp-write8 (ash (- a #xFFFA01) -1) v) :width 8 :quiet t)
  (mfp-high (:decode #xFFFFF1 #xFFFA21) :read (mfp-read8 (ash (- a #xFFFA01) -1))
                                        :write (mfp-write8 (ash (- a #xFFFA01) -1) v) :width 8 :quiet t)
  (mfp-even #xFFFA00 #x30 :read #xFF :write :ignored :width 8 :quiet t)
  (acia     #xFFFC00 #x8 :read (acia-read8 off) :write (acia-write8 off v) :width 8 :quiet t)
  (nothing  #x000000 #x1000000 :read (st-bus-error a 0) :write (st-bus-error a 1) :width 8))

(defun st-read8 (a)
  "8-bit bus read at 24-bit address A (may raise Bus Error)"
  (declare (type u32 a))
  (st-map-read8 a))

(defun st-write8 (a v)
  "8-bit bus write at 24-bit address A"
  (declare (type u32 a) (type u8 v))
  (st-map-write8 a v))

(defun st-write16 (a v)
  "16-bit big-endian bus write at 24-bit address A"
  (declare (type u32 a) (type u16 v))
  (st-map-write16 a v))

(defun st-read16 (a)
  "16-bit big-endian bus read at 24-bit address A"
  (declare (type u32 a))
  (st-map-read16 a))

(defun st-peek16 (a)
  (declare (type u32 a))
  (logior (ash (st-peek8 a) 8)
          (st-peek8 (logand (+ a 1) #xFFFFFF))))

;;; ---- M68K bus callbacks (src/isa/m68k/bus.lisp) -------------------------------------

(defun m68k-bus-read8 (a)
  (declare (type u32 a))
  (st-cycles +bus-clocks+)
  (st-read8 a))

(defun m68k-bus-read16 (a)
  (declare (type u32 a))
  (st-cycles +bus-clocks+)
  (st-read16 a))

(defun m68k-bus-read32 (a)
  (declare (type u32 a))
  (st-cycles +bus-clocks+)
  (let ((hi (st-read16 a)))
    (declare (type u16 hi))
    (if (/= (m68k-exc *cpu*) 0)
        0
        (progn
          (st-cycles +bus-clocks+)
          (logior (ash hi 16) (st-read16 (logand (+ a 2) #xFFFFFF)))))))

(defun m68k-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (st-cycles +bus-clocks+)
  (st-write8 a v)
  nil)

(defun m68k-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (st-cycles +bus-clocks+)
  (st-write16 a v)
  nil)

(defun m68k-bus-write32 (a v)
  (declare (type u32 a) (type u32 v))
  (st-cycles +bus-clocks+)
  (st-write16 a (logand (ash v -16) #xFFFF))
  (when (= (m68k-exc *cpu*) 0)
    (st-cycles +bus-clocks+)
    (st-write16 (logand (+ a 2) #xFFFFFF) (logand v #xFFFF)))
  nil)

(defun m68k-bus-peek16 (a)
  (declare (type u32 a))
  (st-peek16 a))

(defun m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec))
  (cond
    ((= level 6) (mfp-iack))
    ((= level 4)
     (setq *vbl-pending* 0)
     (st-update-irq)
     +ivec-autovector+)
    ((= level 2)
     (setq *hbl-pending* 0)
     (st-update-irq)
     +ivec-autovector+)
    (t ivec)))
