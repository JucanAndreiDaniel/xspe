;;;; mem.lisp - CAVE 68000 24-bit memory map: ROM, RAM, video memories, inputs and the MSM6295.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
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

;; layer 0's control and the inputs are words, their high byte at the even address.  A word drops A0 and is its two
;; bytes, the even one first
(defbusmap cave (:bits 24 :sizes (8 16) :width 8 :order :be :aligned :even :peek (8) :open #xFF)
  (prom    #x000000 #x80000 :rom +prom+ :wraps *prom-size* :when (> *prom-size* 0))
  (no-prom #x000000 #x80000 :read 0)
  (ram     #x100000 #x10000 :ram +ram+ :after-write (code-line-check a))
  (sprram  #x200000 #x10000 :ram +sprram+)
  (tmap    #x300000 #x08000 :ram +tmap+)
  (vid-hi  #x400000 1 :count 3 :stride 2 :value (ldb (byte 8 8) (aref *vid-regs* i)) :access :wo)
  (vid-lo  #x400001 1 :count 3 :stride 2 :value (ldb (byte 8 0) (aref *vid-regs* i)) :access :wo)
  (palram  #x500000 #x10000 :ram +palram+)
  (in0-hi  #x600000 1 :value (ldb (byte 8 8) *in0*) :access :ro)
  (in0-lo  #x600001 1 :value (ldb (byte 8 0) *in0*) :access :ro)
  (in1-hi  #x600002 1 :value (ldb (byte 8 8) *in1*) :access :ro)
  (in1-lo  #x600003 1 :value (ldb (byte 8 0) *in1*) :access :ro)
  (msm     #x800001 1 :read (msm-read-status) :write (msm-write v)))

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
