;;;; mem.lisp - Atari ST 24-bit memory map, bus errors, cycle clock and M68K bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#1259): this machine's bus, its regions tested in code. Wanted: DEFBUSMAP.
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

(defun st-rom-hit (a)
  "return byte offset into loaded TOS ROM if A hits it, else #xFFFFFFFF"
  (declare (type u32 a))
  (if (and (> *rom-size* 0) (>= a *rom-base*) (< a (+ *rom-base* *rom-size*)))
      (- a *rom-base*)
      #xFFFFFFFF))

(defun st-peek8 (a)
  "side-effect-free 8-bit read from 24-bit Atari ST address A"
  (declare (type u32 a))
  (let ((addr (logand a #xFFFFFF)))
    (declare (type u32 addr))
    (cond
      ;; Reset-vector ROM overlay at $000000-$000007 when TOS ROM is loaded
      ((and (< addr 8) (> *rom-size* 0))
       (mem-read 8 (+ +rom+ addr)))
      ((< addr *ram-size*)
       (mem-read 8 (+ +ram+ addr)))
      ((/= (st-rom-hit addr) #xFFFFFFFF)
       (mem-read 8 (+ +rom+ (st-rom-hit addr))))
      ((= addr #xFF8001) *mmu-memconf*)
      ((and (>= addr #xFF8200) (<= addr #xFF8263))
       (shifter-read8 (- addr #xFF8200)))
      ((and (>= addr #xFF8800) (<= addr #xFF88FF))
       (ym-read8 (logand addr 3)))
      ((and (>= addr #xFFFA00) (<= addr #xFFFA2F))
       (if (= (logand addr 1) 1)
           (mfp-read8 (ash (- addr #xFFFA01) -1))
           #xFF))
      ((and (>= addr #xFFFC00) (<= addr #xFFFC07))
       (acia-read8 (- addr #xFFFC00)))
      (t 0))))

(defun st-peek16 (a)
  (declare (type u32 a))
  (logior (ash (st-peek8 a) 8)
          (st-peek8 (logand (+ a 1) #xFFFFFF))))

(defun st-read8 (a)
  "8-bit bus read at 24-bit address A (may raise Bus Error)"
  (declare (type u32 a))
  (let ((addr (logand a #xFFFFFF)))
    (declare (type u32 addr))
    (cond
      ((and (< addr 8) (> *rom-size* 0))
       (mem-read 8 (+ +rom+ addr)))
      ((< addr *ram-size*)
       (mem-read 8 (+ +ram+ addr)))
      ((/= (st-rom-hit addr) #xFFFFFFFF)
       (mem-read 8 (+ +rom+ (st-rom-hit addr))))
      ((= addr #xFF8001) *mmu-memconf*)
      ((and (>= addr #xFF8200) (<= addr #xFF8263))
       (shifter-read8 (- addr #xFF8200)))
      ((and (>= addr #xFF8800) (<= addr #xFF88FF))
       (ym-read8 (logand addr 3)))
      ((and (>= addr #xFFFA00) (<= addr #xFFFA2F))
       (if (= (logand addr 1) 1)
           (mfp-read8 (ash (- addr #xFFFA01) -1))
           #xFF))
      ((and (>= addr #xFFFC00) (<= addr #xFFFC07))
       (acia-read8 (- addr #xFFFC00)))
      (t (st-bus-error addr 0)))))

(defun st-read16 (a)
  "16-bit big-endian bus read at 24-bit address A"
  (declare (type u32 a))
  (let ((addr (logand a #xFFFFFF)))
    (declare (type u32 addr))
    (cond
      ((and (< addr 8) (> *rom-size* 0))
       (logior (ash (mem-read 8 (+ +rom+ addr)) 8)
               (mem-read 8 (+ +rom+ addr 1))))
      ((< (+ addr 1) *ram-size*)
       (logior (ash (mem-read 8 (+ +ram+ addr)) 8)
               (mem-read 8 (+ +ram+ addr 1))))
      ((/= (st-rom-hit addr) #xFFFFFFFF)
       (let ((off (st-rom-hit addr)))
         (declare (type u32 off))
         (logior (ash (mem-read 8 (+ +rom+ off)) 8)
                 (mem-read 8 (+ +rom+ off 1)))))
      ((and (>= addr #xFF8200) (<= addr #xFF8262))
       (shifter-read16 (- addr #xFF8200)))
      (t
       (let ((hi (st-read8 addr)))
         (declare (type u8 hi))
         (if (/= (m68k-exc *cpu*) 0)
             0
             (logior (ash hi 8) (st-read8 (logand (+ addr 1) #xFFFFFF)))))))))

(defun st-write8 (a v)
  "8-bit bus write at 24-bit address A"
  (declare (type u32 a) (type u8 v))
  (let ((addr (logand a #xFFFFFF)))
    (declare (type u32 addr))
    (cond
      ((< addr *ram-size*)
       (mem-write 8 (+ +ram+ addr) v))
      ((/= (st-rom-hit addr) #xFFFFFFFF)
       ;; Writes to ROM raise Bus Error on ST
       (st-bus-error addr 1))
      ((= addr #xFF8001)
       (setq *mmu-memconf* (logand v #x0F)))
      ((and (>= addr #xFF8200) (<= addr #xFF8263))
       (shifter-write8 (- addr #xFF8200) v))
      ((and (>= addr #xFF8800) (<= addr #xFF88FF))
       (ym-write8 (logand addr 3) v))
      ((and (>= addr #xFFFA00) (<= addr #xFFFA2F))
       (when (= (logand addr 1) 1)
         (mfp-write8 (ash (- addr #xFFFA01) -1) v)))
      ((and (>= addr #xFFFC00) (<= addr #xFFFC07))
       (acia-write8 (- addr #xFFFC00) v))
      (t (st-bus-error addr 1))))
  nil)

(defun st-write16 (a v)
  "16-bit big-endian bus write at 24-bit address A"
  (declare (type u32 a) (type u16 v))
  (let ((addr (logand a #xFFFFFF)))
    (declare (type u32 addr))
    (cond
      ((< (+ addr 1) *ram-size*)
       (mem-write 8 (+ +ram+ addr) (logand (ash v -8) #xFF))
       (mem-write 8 (+ +ram+ addr 1) (logand v #xFF)))
      ((and (>= addr #xFF8200) (<= addr #xFF8262))
       (shifter-write16 (- addr #xFF8200) v))
      (t
       (st-write8 addr (logand (ash v -8) #xFF))
       (when (= (m68k-exc *cpu*) 0)
         (st-write8 (logand (+ addr 1) #xFFFFFF) (logand v #xFF))))))
  nil)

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
