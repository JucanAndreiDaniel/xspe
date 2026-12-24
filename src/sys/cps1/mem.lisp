;;;; mem.lisp - CPS-1 68000 24-bit memory map, CPS-A/B registers, JAMMA inputs & bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 68000 24-bit address space (big-endian):
;;;;   000000h-3FFFFFh  Program ROM (up to 4 MiB)
;;;;   800000h-8000FFh  JAMMA inputs (P1/P2/Coins/Start/DIPs, active-low)
;;;;   800100h-80013Fh  CPS-A custom PPU registers (32 words)
;;;;   800140h-80017Fh  CPS-B custom PPU registers + 16x16 hardware multiplier (32 words)
;;;;   800180h / 800188h Sound command & fade latches to Z80
;;;;   900000h-92FFFFh  192 KiB GFX RAM
;;;;   FF0000h-FFFFFFh  64 KiB 68000 Work RAM

(in-package :sys.cps1)

(declaim (type u16 *jamma-p1p2* *jamma-sys* *dip-a* *dip-b* *dip-c*))
(defparameter *jamma-p1p2* #xFFFF)      ; high byte = P2, low byte = P1 (active-low)
(defparameter *jamma-sys* #xFFFF)       ; coins, start1/2, service (active-low)
(defparameter *dip-a* #xFFFF)
(defparameter *dip-b* #xFFFF)
(defparameter *dip-c* #xFFFF)
;; Work RAM: FF0000h, and FFFF0000h by a short absolute address
(define-code-watch :base #xFF0000 :bytes #x10000 :views (0 #xFF000000))

(defun cps-mem-power-on ()
  (setq *jamma-p1p2* #xFFFF *jamma-sys* #xFFFF
        *dip-a* #xFFFF *dip-b* #xFFFF *dip-c* #xFFFF)
  (dotimes (i #x10000) (mem-write 8 (+ +ram+ i) 0))
  nil)

(defun cps-pad-set (player mask)
  "map generic host pad MASK to active-low CPS-1 JAMMA P1/P2 & Start/Coin inputs"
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
    (if (= (logand player 1) 0)
        (setq *jamma-p1p2* (logior (logand *jamma-p1p2* #xFF00) b))
        (setq *jamma-p1p2* (logior (logand *jamma-p1p2* #x00FF) (ash b 8)))))
  nil)

;;; The window at 800000h, registers of 16 bits: the inputs and the DIP switches, the CPS-A's and the CPS-B's registers, the
;;; sound latches. The CPS-B multiplies its registers 15h and 16h; 17h and 18h read the product.
(defmacro cps-product () '(* (aref *cps-b* #x15) (aref *cps-b* #x16)))
(defdevice cps-io :size #x200 :width 16 :order :be :lanes t :rest #xFFFF)
(defdevreg cps-io players    #x000 :access :ro :read *jamma-p1p2*)
(defdevreg cps-io system     #x018 :access :ro :read *jamma-sys*)
(defdevreg cps-io dip-a      #x01A :access :ro :read *dip-a*)
(defdevreg cps-io dip-b      #x01C :access :ro :read *dip-b*)
(defdevreg cps-io dip-c      #x01E :access :ro :read *dip-c*)
(defdevreg cps-io cps-a      (#x100 :count 32) :place (aref *cps-a* i))
(defdevreg cps-io cps-b      (#x140 :count 23) :place (aref *cps-b* i))
(defdevreg cps-io product-hi #x16E :access :ro :read (ldb (byte 16 16) (cps-product)))
(defdevreg cps-io product-lo #x170 :access :ro :read (ldb (byte 16 0) (cps-product)))
(defdevreg cps-io cps-b-19   (#x172 :count 7) :place (aref *cps-b* (+ i #x19)))
(defdevreg cps-io sound-cmd  #x180 :access :wo :keep 0 :write ((z80-catch-up) (setq *sound-cmd* (logand v #xFF))))
(defdevreg cps-io sound-fade #x188 :access :wo :keep 0 :write ((z80-catch-up) (setq *sound-fade* (logand v #xFF))))
(define-device-access cps-io :parts (cps-io-load cps-io-store))

;; the sound latches take what is written, at either byte; the rest of the window keeps the byte not written
(defbusmap cps-map (:bits 24 :sizes (8 16) :order :be :aligned :even :open #xFF)
  (prom       #x000000 #x400000 :rom +prom+ :wraps *prom-size* :width 8 :when (> *prom-size* 0))
  (sound-cmd  #x800180 2 :write (cps-io-write #x180 v #xFFFF))
  (sound-fade #x800188 2 :write (cps-io-write #x188 v #xFFFF))
  (io         #x800000 #x200 :read cps-io-load :write cps-io-store)
  (gfxram     #x900000 #x30000 :ram +gfxram+)
  (ram        #xFF0000 #x10000 :ram +ram+ :after-write (code-line-check a)))

(defun cps-read8 (a)
  (declare (type u32 a))
  (cps-map-read8 a))

(defun cps-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (cps-map-write8 a v))

(defun cps-read16 (a)
  (declare (type u32 a))
  (cps-map-read16 a))

(defun cps-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (cps-map-write16 a v))

(defun cps-peek16 (a)
  (declare (type u32 a))
  (cps-read16 a))

;;; ---- 68000 bus callbacks (redefining src/isa/m68k/bus.lisp) ----------------------------------

(defun isa.m68k::m68k-bus-read8 (a)
  (declare (type u32 a))
  (let ((v (cps-read8 a)))
    (declare (type u8 v))
    (cps-cycles +bus-clocks+)
    v))

(defun isa.m68k::m68k-bus-read16 (a)
  (declare (type u32 a))
  (let ((v (cps-read16 a)))
    (declare (type u16 v))
    (cps-cycles +bus-clocks+)
    v))

(defun isa.m68k::m68k-bus-read32 (a)
  (declare (type u32 a))
  (let ((hi (isa.m68k::m68k-bus-read16 a))
        (lo (isa.m68k::m68k-bus-read16 (wrap 32 (+ a 2)))))
    (declare (type u16 hi lo))
    (logior (ash hi 16) lo)))

(defun isa.m68k::m68k-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (cps-write8 a v)
  (cps-cycles +bus-clocks+)
  nil)

(defun isa.m68k::m68k-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (cps-write16 a v)
  (cps-cycles +bus-clocks+)
  nil)

(defun isa.m68k::m68k-bus-write32 (a v)
  (declare (type u32 a v))
  (isa.m68k::m68k-bus-write16 a (ash v -16))
  (isa.m68k::m68k-bus-write16 (wrap 32 (+ a 2)) (logand v #xFFFF))
  nil)

(defun isa.m68k::m68k-bus-peek16 (a)
  (declare (type u32 a))
  (cps-peek16 a))

(defun isa.m68k::m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec) (ignore ivec))
  (when (= level 2)
    (setf (m68k-irq *cpu*) 0))
  +ivec-autovector+)
