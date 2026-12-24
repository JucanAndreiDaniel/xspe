;;;; lspc.lisp - LSPC2 video processor: 68 KiB VRAM, dual-bank palette RAM, IRQs, fix and sprite rendering.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Neo Geo LSPC2 (320x224 visible over 264 scanlines):
;;;; - VRAM: 64 KiB fast (0000h-7FFFh: SCB1 sprites 0000h-6FFFh, 40x32 fix map
;;;;   7000h-74FFh) + 3 KiB slow (8000h-85FFh: SCB2 shrink, SCB3 Y/height, SCB4 X).
;;;; - Palette RAM: two 8 KiB banks (4096 entries each); entry FFFh is backdrop.
;;;;   16-bit format: D R0 G0 B0 R4..R1 G4..G1 B4..B1.
;;;; - IRQs: level 1 VBlank (ack bit 2), level 2 raster timer (ack bit 1),
;;;;   level 3 cold boot (ack bit 0).

(in-package :sys.neogeo)

(declaim (type u16 *vram-addr* *vram-mod* *vram-buf* *lspc-mode*)
         (type u32 *timer-reload* *timer-count*)
         (type u8 *pal-bank* *shadow-mode* *irq-pending* *auto-anim* *auto-anim-cnt*
               *watchdog-frames* *use-brd-fix*))

(defparameter *vram-addr* 0)
(defparameter *vram-mod* 0)
(defparameter *vram-buf* 0)
(defparameter *lspc-mode* 0)
(defparameter *timer-reload* 0)
(defparameter *timer-count* 0)
(defparameter *pal-bank* 0)
(defparameter *shadow-mode* 0)
(defparameter *irq-pending* 0)          ; bit 0 cold, bit 1 timer, bit 2 vblank
(defparameter *auto-anim* 0)
(defparameter *auto-anim-cnt* 0)
(defparameter *watchdog-frames* 0)
(defparameter *use-brd-fix* 0)

(defun vram-phys-idx (a)
  "map 16-bit LSPC2 VRAM word address A to word index 0..87FFh"
  (declare (type u16 a))
  (if (< a #x8000) a (logior #x8000 (logand a #x7FF))))

(defun vram-read16 (a)
  (declare (type u16 a))
  (mem-read 16 (+ +vram+ (* 2 (vram-phys-idx a)))))

(defun vram-write16 (a v)
  (declare (type u16 a v))
  (mem-write 16 (+ +vram+ (* 2 (vram-phys-idx a))) v)
  nil)

(defun pal-read16 (idx)
  (declare (type u16 idx))
  (mem-read 16 (+ +palram+ (* *pal-bank* #x2000) (* 2 (logand idx #xFFF)))))

(defun pal-write16 (idx v)
  (declare (type u16 idx v))
  (mem-write 16 (+ +palram+ (* *pal-bank* #x2000) (* 2 (logand idx #xFFF))) v)
  nil)

(defun neo-chan8 (c5 dark)
  (declare (type u8 c5 dark))
  (let* ((c6 (if (= c5 0) 0 (logior (ash c5 1) (logxor dark 1))))
         (s6 (if (= *shadow-mode* 1) (ash c6 -1) c6)))
    (declare (type u8 c6 s6))
    (floor (* s6 255) 63)))

(defun neo-colour-rgb (c)
  "convert 16-bit Neo Geo palette word C (D R0 G0 B0 R4..1 G4..1 B4..1) -> #x00RRGGBB"
  (declare (type u16 c))
  (let ((dark (ldb (byte 1 15) c))
        (r5 (logior (ash (ldb (byte 4 8) c) 1) (ldb (byte 1 14) c)))
        (g5 (logior (ash (ldb (byte 4 4) c) 1) (ldb (byte 1 13) c)))
        (b5 (logior (ash (ldb (byte 4 0) c) 1) (ldb (byte 1 12) c))))
    (declare (type u8 dark r5 g5 b5))
    (logior (ash (neo-chan8 r5 dark) 16)
            (ash (neo-chan8 g5 dark) 8)
            (neo-chan8 b5 dark))))

(defun lspc-update-irq ()
  "drive the 68000 IPL lines from *IRQ-PENDING* (cold=3, timer=2, vblank=1)"
  (setf (m68k-irq *cpu*)
        (cond ((logbitp 0 *irq-pending*) 3)
              ((logbitp 1 *irq-pending*) 2)
              ((logbitp 2 *irq-pending*) 1)
              (t 0)))
  nil)

(defun lspc-schedule-timer ()
  (if (and (logbitp 4 *lspc-mode*) (= (logand *lspc-mode* #x80) 0) (> *timer-count* 0))
      ;; timer decrements at 6 MHz pixel clock = 4 master clocks per tick
      (sched-in +ev-timer+ (* (the u64 *timer-count*) 4))
      (sched-cancel +ev-timer+))
  nil)

(defun lspc-timer-event ()
  (setq *irq-pending* (logior *irq-pending* 2))
  (lspc-update-irq)
  (if (logbitp 6 *lspc-mode*)
      (progn (setq *timer-count* *timer-reload*) (lspc-schedule-timer))
      (sched-cancel +ev-timer+))
  nil)

;;; ---- LSPC2 scanline renderer (320x224) -------------------------------------------------------

(defun put-pixel (x y rgb)
  (declare (type u32 x y rgb))
  (mem-write 32 (+ +screen+ (* 4 (+ x (* +screen-w+ y)))) rgb :le)
  nil)

(defun lspc-draw-sprites (y)
  "draw active Neo Geo sprites overlapping visible scanline Y (0..223)"
  (declare (type u32 y))
  (when (> *crom-size* 0)
    (let ((screen-y (+ y 16))
          (cur-x 0) (cur-y 0) (cur-h 0)
          (max-tiles (ash *crom-size* -7)))
      (declare (type u32 screen-y cur-x cur-y cur-h max-tiles))
      (loop for s of-type u32 from 1 below 381 do
        (let* ((scb3 (vram-read16 (+ #x8200 s)))
               (sticky (ldb (byte 1 6) scb3)))
          (declare (type u16 scb3) (type u8 sticky))
          (if (= sticky 1)
              (setq cur-x (logand (+ cur-x 16) #x1FF))
              (let ((scb4 (vram-read16 (+ #x8400 s))))
                (declare (type u16 scb4))
                (setq cur-x (logand (ash scb4 -7) #x1FF)
                      cur-y (logand (- 496 (ash scb3 -7)) #x1FF)
                      cur-h (min (logand scb3 #x3F) 32))))
          (when (> cur-h 0)
            (let ((dy (logand (- screen-y cur-y) #x1FF)))
              (declare (type u32 dy))
              (when (< dy (* cur-h 16))
                (let* ((tr (ash dy -4))
                       (scb1-addr (+ (* s 64) (* tr 2)))
                       (w0 (vram-read16 scb1-addr))
                       (w1 (vram-read16 (+ scb1-addr 1)))
                       (tile (logior w0 (ash (logand (ash w1 -4) #xF) 16)))
                       (pal (ash w1 -8))
                       (vflip (ldb (byte 1 1) w1))
                       (hflip (ldb (byte 1 0) w1))
                       (ty (if (= vflip 1) (- 15 (logand dy #xF)) (logand dy #xF))))
                  (declare (type u32 tr scb1-addr tile ty) (type u16 w0 w1) (type u8 pal vflip hflip))
                  (when (< tile max-tiles)
                    (let ((tile-base (* tile 128)))
                      (declare (type u32 tile-base))
                      (dotimes (px 16)
                        (let ((sx (logand (+ cur-x px) #x1FF)))
                          (declare (type u32 sx))
                          (when (< sx +screen-w+)
                            (let* ((tx (if (= hflip 1) (- 15 px) px))
                                   (half (if (< tx 8) 64 0))
                                   (bit (logand tx 7))
                                   (row (+ +crom+ tile-base half (* ty 4)))
                                   (c (logior (ldb (byte 1 bit) (mem-read 8 row))
                                              (ash (ldb (byte 1 bit) (mem-read 8 (+ row 1))) 1)
                                              (ash (ldb (byte 1 bit) (mem-read 8 (+ row 2))) 2)
                                              (ash (ldb (byte 1 bit) (mem-read 8 (+ row 3))) 3))))
                              (declare (type u32 tx half row) (type u8 bit c))
                              (when (/= c 0)
                                (put-pixel sx y (neo-colour-rgb (pal-read16 (+ (* pal 16) c)))))))))))))))))))
  nil)

(defun lspc-draw-fix (y)
  "draw the 40x28 Neo Geo fix layer over visible scanline Y (0..223)"
  (declare (type u32 y))
  (when (> *srom-size* 0)
    (let* ((fy (+ y 16))
           (row (ash fy -3))
           (ty (logand fy 7))
           (max-tiles (ash *srom-size* -5)))
      (declare (type u32 fy row ty max-tiles))
      (dotimes (col 40)
        (let* ((entry (vram-read16 (+ #x7000 (* col 32) row)))
               (tile (logand entry #xFFF))
               (pal (ash entry -12)))
          (declare (type u16 entry tile) (type u8 pal))
          (when (< tile max-tiles)
            (let ((base (+ +srom+ (* tile 32)))
                  (x0 (* col 8)))
              (declare (type u32 base x0))
              (dotimes (tx 8)
                (let* ((strip (logxor (ash tx -1) 2))
                       (b (mem-read 8 (+ base (* strip 8) ty)))
                       (c (if (= (logand tx 1) 0) (logand b #xF) (ash b -4))))
                  (declare (type u32 strip) (type u8 b c))
                  (when (/= c 0)
                    (put-pixel (+ x0 tx) y (neo-colour-rgb (pal-read16 (+ (* pal 16) c)))))))))))))
  nil)

(defun lspc-render-line (y)
  "render visible scanline Y (0..223) into +SCREEN+"
  (declare (type u32 y))
  (let ((bg (neo-colour-rgb (pal-read16 #xFFF))))
    (declare (type u32 bg))
    (dotimes (x +screen-w+)
      (put-pixel x y bg)))
  (lspc-draw-sprites y)
  (lspc-draw-fix y)
  nil)

(declaim (notinline z80-catch-up))
(defun z80-catch-up () nil)

(defun lspc-line-event ()
  "advance one scanline: render active lines, raise VBlank IRQ at line 224, catch up Z80"
  (let ((line *vline*))
    (declare (type u16 line))
    (when (< line +screen-h+)
      (lspc-render-line line))
    (z80-catch-up)
    (setq line (+ line 1))
    (when (= line +screen-h+)
      ;; VBlank begins: raise level 1 IRQ, tick auto-animation and complete frame
      (setq *irq-pending* (logior *irq-pending* 4)
            *frames* (+ *frames* 1)
            *frame-done* 1)
      (when (= (logand *lspc-mode* 8) 0)
        (let ((speed (ash *lspc-mode* -8)))
          (declare (type u8 speed))
          (if (>= *auto-anim-cnt* speed)
              (setq *auto-anim-cnt* 0 *auto-anim* (logand (+ *auto-anim* 1) 7))
              (setq *auto-anim-cnt* (+ *auto-anim-cnt* 1)))))
      (when (logbitp 6 *lspc-mode*)
        (setq *timer-count* *timer-reload*)
        (lspc-schedule-timer))
      (lspc-update-irq)
      (neogeo-frame))
    (when (>= line +lines-per-frame+)
      (setq line 0))
    (setq *vline* line)
    (sched-in +ev-line+ +line-clocks+))
  nil)

;; LSPC2's registers: what a word reads and what a word written there does are different things
(defdevice lspc-reg :size 16 :width 16 :order :be :rest 0)
(defdevreg lspc-reg vram-addr 0 :keep 0 :read *vram-buf*
  :write ((setq *vram-addr* v
                *vram-buf* (vram-read16 v))))
(defdevreg lspc-reg vram-data 2 :keep 0 :read *vram-buf*
  :write ((vram-write16 *vram-addr* v)
          (let ((next (wrap 16 (+ *vram-addr* *vram-mod*))))
            (declare (type u16 next))
            ;; preserve bit 15 when crossing within fast/slow VRAM banks
            (setq *vram-addr* (logior (logand *vram-addr* #x8000) (logand next #x7FFF))
                  *vram-buf* (vram-read16 *vram-addr*)))))
(defdevreg lspc-reg vram-mod  4 :place *vram-mod*)
(defdevreg lspc-reg mode      6 :keep 0                          ; reads the raster line and the auto animation
  :read (logior (ash (logand (+ *vline* #x100) #x1FF) 7) *auto-anim*)
  :write ((setq *lspc-mode* v) (lspc-schedule-timer)))
(defdevreg lspc-reg timer-high 8 :access :wo :keep 0
  :write ((setq *timer-reload* (logior (ash v 16) (logand *timer-reload* #xFFFF)))))
(defdevreg lspc-reg timer-low #xA :access :wo :keep 0
  :write ((setq *timer-reload* (logior (logand *timer-reload* #xFFFF0000) v))
          (when (logbitp 5 *lspc-mode*)
            (setq *timer-count* *timer-reload*)
            (lspc-schedule-timer))))
(defdevreg lspc-reg irq-ack   #xC :access :wo :keep 0
  :write ((setq *irq-pending* (logandc2 *irq-pending* (logand v 7)))
          (lspc-update-irq)))
(define-device-access lspc-reg)

(defun lspc-read16 (off)
  "read 16-bit LSPC2 register at offset OFF (0..Eh)"
  (declare (type u32 off))
  (lspc-reg-read (logand off #xE)))

(defun lspc-write16 (off v)
  "write 16-bit LSPC2 register at offset OFF (0..Eh)"
  (declare (type u32 off) (type u16 v))
  (lspc-reg-write (logand off #xE) v)
  nil)

(defun lspc-power-on ()
  (setq *vram-addr* 0 *vram-mod* 1 *vram-buf* 0 *lspc-mode* 0
        *timer-reload* 0 *timer-count* 0 *pal-bank* 0 *shadow-mode* 0
        *irq-pending* 0 *auto-anim* 0 *auto-anim-cnt* 0
        *watchdog-frames* 0 *watchdog-kicks* 0 *use-brd-fix* 0 *vline* 0)
  (dotimes (i #x8800) (mem-write 16 (+ +vram+ (* 2 i)) 0))
  (dotimes (i #x2000) (mem-write 16 (+ +palram+ (* 2 i)) 0))
  (dotimes (i (* +screen-w+ +screen-h+)) (mem-write 32 (+ +screen+ (* 4 i)) 0 :le))
  (sched-in +ev-line+ +line-clocks+)
  nil)
