;;;; mem.lisp - CAVE 68000 24-bit memory map: ROM, RAM, video memories, inputs and the MSM6295.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#1259): this machine's bus, its regions tested in code. Wanted: DEFBUSMAP.
;;;;
;;;; One board's map ([MAME-ARCADE], docs/refs.md, src/mame/atlus/cave.cpp, line 1104; facts only):
;;;;   000000h-07FFFFh  512 KiB Program ROM
;;;;   100000h-10FFFFh   64 KiB Work RAM (the board's is battery backed; ours is cleared at power-on)
;;;;   200000h-20FFFFh   64 KiB Sprite RAM (our renderer reads the first 4 KiB)
;;;;   300000h-307FFFh   32 KiB Layer 0 (the board has this one layer)
;;;;   400000h-400005h    6 B   Layer 0 control (W): scroll X, scroll Y
;;;;   500000h-50FFFFh   64 KiB Palette RAM
;;;;   600000h, 600002h         Inputs (R)
;;;;   800001h           R/W    OKI MSM6295 status / command
;;;; Not modelled, writes ignored and reads FFh: the sprite chip's registers (700000h-70007Fh), the interrupt's
;;;; cause (700000h-700007h, R), the watchdog (700068h), lamps and hopper (C00001h), the EEPROM (E00001h). The
;;;; formats of the tile, sprite and palette words are ours, not the board's chips'.

(in-package :sys.cave)

(declaim (type u16 *in0* *in1*))
(defparameter *in0* #xFFFF)
(defparameter *in1* #xFFFF)
;; Work RAM
(define-code-watch :base #x100000 :bytes #x10000 :views (0))

(defun cave-mem-power-on ()
  (setq *in0* #xFFFF *in1* #xFFFF)
  (dotimes (i #x10000) (mem-write 8 (+ +ram+ i) 0))
  nil)

(defun cave-prom-read8 (off)
  (declare (type u32 off))
  (if (> *prom-size* 0)
      (mem-read 8 (+ +prom+ (mod off *prom-size*)))
      0))

(defun cave-read8 (a)
  (declare (type u32 a))
  (let ((addr (logand a #xFFFFFF)))
    (declare (type u32 addr))
    (cond
      ((< addr #x080000) (cave-prom-read8 addr))
      ((and (>= addr #x100000) (< addr #x110000)) (mem-read 8 (+ +ram+ (- addr #x100000))))
      ((and (>= addr #x200000) (< addr #x210000)) (mem-read 8 (+ +sprram+ (- addr #x200000))))
      ((and (>= addr #x300000) (< addr #x308000)) (mem-read 8 (+ +tmap+ (- addr #x300000))))
      ((and (>= addr #x500000) (< addr #x510000)) (mem-read 8 (+ +palram+ (- addr #x500000))))
      ((and (>= addr #x600000) (< addr #x600004))
       (let ((w (if (< addr #x600002) *in0* *in1*)))
         (if (= (logand addr 1) 0) (ash w -8) (logand w #xFF))))
      ((= addr #x800001) (msm-read-status))
      (t #xFF))))

(defun cave-read16 (a)
  (declare (type u32 a))
  (let ((addr (logand a #xFFFFFE)))
    (declare (type u32 addr))
    (logior (ash (cave-read8 addr) 8) (cave-read8 (+ addr 1)))))

(defun cave-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (let ((addr (logand a #xFFFFFF)))
    (declare (type u32 addr))
    (cond
      ((and (>= addr #x100000) (< addr #x110000))
       (let ((off (- addr #x100000)))
         (declare (type u32 off))
         (mem-write 8 (+ +ram+ off) v)
         (code-line-check addr)))
      ((and (>= addr #x200000) (< addr #x210000)) (mem-write 8 (+ +sprram+ (- addr #x200000)) v))
      ((and (>= addr #x300000) (< addr #x308000)) (mem-write 8 (+ +tmap+ (- addr #x300000)) v))
      ((and (>= addr #x400000) (< addr #x400006))
       (let* ((idx (ash (logand addr #x7) -1))
              (cur (aref *vid-regs* idx)))
         (setf (aref *vid-regs* idx)
               (if (= (logand addr 1) 0)
                   (logior (ash (the u16 v) 8) (logand cur #xFF))
                   (logior (logand cur #xFF00) v)))))
      ((and (>= addr #x500000) (< addr #x510000)) (mem-write 8 (+ +palram+ (- addr #x500000)) v))
      ((= addr #x800001) (msm-write v))
      (t nil)))
  nil)

(defun cave-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (let ((addr (logand a #xFFFFFE)))
    (declare (type u32 addr))
    (cave-write8 addr (ash v -8))
    (cave-write8 (+ addr 1) (logand v #xFF)))
  nil)

(defun cave-peek16 (a)
  (declare (type u32 a))
  (cave-read16 a))

;;; ---- 68000 Bus Callbacks (redefining src/isa/m68k/bus.lisp) ------------------------------------

(defun isa.m68k::m68k-bus-read8 (a)
  (declare (type u32 a))
  (let ((v (cave-read8 a))) (cave-cycles +bus-clocks+) v))

(defun isa.m68k::m68k-bus-read16 (a)
  (declare (type u32 a))
  (let ((v (cave-read16 a))) (cave-cycles +bus-clocks+) v))

(defun isa.m68k::m68k-bus-read32 (a)
  (declare (type u32 a))
  (let ((hi (isa.m68k::m68k-bus-read16 a))
        (lo (isa.m68k::m68k-bus-read16 (wrap 32 (+ a 2)))))
    (declare (type u16 hi lo))
    (logior (ash hi 16) lo)))

(defun isa.m68k::m68k-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (cave-write8 a v) (cave-cycles +bus-clocks+) nil)

(defun isa.m68k::m68k-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (cave-write16 a v) (cave-cycles +bus-clocks+) nil)

(defun isa.m68k::m68k-bus-write32 (a v)
  (declare (type u32 a v))
  (isa.m68k::m68k-bus-write16 a (ash v -16))
  (isa.m68k::m68k-bus-write16 (wrap 32 (+ a 2)) (logand v #xFFFF))
  nil)

(defun isa.m68k::m68k-bus-peek16 (a)
  (declare (type u32 a))
  (cave-peek16 a))

(defun isa.m68k::m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec) (ignore ivec))
  (when (= level 1)
    (setf (m68k-irq *cpu*) 0))
  +ivec-autovector+)
