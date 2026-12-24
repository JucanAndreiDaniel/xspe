;;;; mem.lisp - Sega System 16B 68000 24-bit memory map, inputs, sound latch & bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 68000 24-bit address space (big-endian):
;;;;   000000h-3FFFFFh  Program ROM (up to 4 MiB)
;;;;   400000h-40FFFFh  64 KiB Tile RAM (4 x 64x32 tilemap pages + scroll regs at 40FF80h)
;;;;   440000h-440FFFh  4 KiB Sprite RAM (128 x 16-byte sprite descriptors)
;;;;   840000h-840FFFh  4 KiB Palette RAM (2048 x 16-bit sBGR555 colours)
;;;;   C40000h-C400FFh  Board I/O inputs (P1/P2/Service/DIPs) & Sound Latch (C40001h)
;;;;   FF0000h-FFFFFFh  64 KiB 68000 Work RAM

(in-package :sys.segas16)

(declaim (type u8 *io-p1* *io-p2* *io-sys* *io-dip1* *io-dip2*))
(defparameter *io-p1* #xFF)
(defparameter *io-p2* #xFF)
(defparameter *io-sys* #xFF)
(defparameter *io-dip1* #xFF)
(defparameter *io-dip2* #xFF)
;; Work RAM: FF0000h, and FFFF0000h by a short absolute address
(define-code-watch :base #xFF0000 :bytes #x10000 :views (0 #xFF000000))

(defun s16-mem-power-on ()
  (setq *io-p1* #xFF *io-p2* #xFF *io-sys* #xFF *io-dip1* #xFF *io-dip2* #xFF)
  (dotimes (i #x10000)
    (mem-write 8 (+ +ram+ i) 0)
    (mem-write 8 (+ +tileram+ i) 0))
  (dotimes (i #x1000)
    (mem-write 8 (+ +sprram+ i) 0)
    (mem-write 8 (+ +palram+ i) 0))
  nil)

(defun s16-pad-set (player mask)
  (declare (type u8 player) (type u16 mask))
  (let ((b #xFF))
    (declare (type u8 b))
    (when (logbitp 7 mask) (setq b (logand b #xFE))) ; Right
    (when (logbitp 6 mask) (setq b (logand b #xFD))) ; Left
    (when (logbitp 5 mask) (setq b (logand b #xFB))) ; Down
    (when (logbitp 4 mask) (setq b (logand b #xF7))) ; Up
    (when (logbitp 0 mask) (setq b (logand b #xEF))) ; B1
    (when (logbitp 1 mask) (setq b (logand b #xDF))) ; B2
    (when (logbitp 2 mask) (setq b (logand b #xBF))) ; B3
    (if (= (logand player 1) 0) (setq *io-p1* b) (setq *io-p2* b)))
  nil)

;; the latch: the Z80 catches up, takes the byte and sees its NMI rise (cleared by z80-catch-up once it steps)
(defun s16-sound-write (v)
  (declare (type u8 v))
  (z80-catch-up)
  (setq *sound-cmd* v)
  (setf (z80-nmi *z80*) 1)
  nil)

;; the board's I/O decodes A0-A3: the inputs at odd addresses, the sound latch at 0 and 1
;; a word drops A0 and is its two bytes, the even one first
(defbusmap s16-map (:bits 24 :sizes (8 16) :width 8 :order :be :aligned :even :peek (8) :open #xFF)
  (prom    #x000000 #x400000 :rom +prom+ :wraps *prom-size* :when (> *prom-size* 0))
  (tileram #x400000 #x010000 :ram +tileram+)
  (sprram  #x440000 #x001000 :ram +sprram+)
  (palram  #x840000 #x001000 :ram +palram+)
  (latch   (:decode #xFFFF0E #xC40000) :write (s16-sound-write v))
  ;; the even byte of an I/O word reads open: a line, so that a word there is its two bytes
  (io-even (:decode #xFFFF01 #xC40000) :read #xFF)
  (io-sys  (:decode #xFFFF0F #xC40001) :value *io-sys* :access :ro)
  (io-p1   (:decode #xFFFF0F #xC40003) :value *io-p1* :access :ro)
  (io-p2   (:decode #xFFFF0F #xC40005) :value *io-p2* :access :ro)
  (io-dip1 (:decode #xFFFF0F #xC40007) :value *io-dip1* :access :ro)
  (io-dip2 (:decode #xFFFF0F #xC40009) :value *io-dip2* :access :ro)
  (ram     #xFF0000 #x010000 :ram +ram+ :after-write (code-line-check a)))

;; the map cannot be named S16: that symbol is CORE's type, and the functions would be CORE's
(defun s16-read8 (a)
  (declare (type u32 a))
  (s16-map-read8 a))

(defun s16-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (s16-map-write8 a v))

(defun s16-read16 (a)
  (declare (type u32 a))
  (s16-map-read16 a))

(defun s16-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (s16-map-write16 a v))

(defun s16-peek16 (a)
  (declare (type u32 a))
  (s16-read16 a))

;;; ---- 68000 bus callbacks (redefining src/isa/m68k/bus.lisp) ----------------------------------

(defun isa.m68k::m68k-bus-read8 (a)
  (declare (type u32 a))
  (let ((v (s16-read8 a)))
    (declare (type u8 v))
    (s16-cycles +bus-clocks+)
    v))

(defun isa.m68k::m68k-bus-read16 (a)
  (declare (type u32 a))
  (let ((v (s16-read16 a)))
    (declare (type u16 v))
    (s16-cycles +bus-clocks+)
    v))

(defun isa.m68k::m68k-bus-read32 (a)
  (declare (type u32 a))
  (let ((hi (isa.m68k::m68k-bus-read16 a))
        (lo (isa.m68k::m68k-bus-read16 (wrap 32 (+ a 2)))))
    (declare (type u16 hi lo))
    (logior (ash hi 16) lo)))

(defun isa.m68k::m68k-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (s16-write8 a v)
  (s16-cycles +bus-clocks+)
  nil)

(defun isa.m68k::m68k-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (s16-write16 a v)
  (s16-cycles +bus-clocks+)
  nil)

(defun isa.m68k::m68k-bus-write32 (a v)
  (declare (type u32 a v))
  (isa.m68k::m68k-bus-write16 a (ash v -16))
  (isa.m68k::m68k-bus-write16 (wrap 32 (+ a 2)) (logand v #xFFFF))
  nil)

(defun isa.m68k::m68k-bus-peek16 (a)
  (declare (type u32 a))
  (s16-peek16 a))

(defun isa.m68k::m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec) (ignore ivec))
  (when (= level 4)
    (setf (m68k-irq *cpu*) 0))
  +ivec-autovector+)
