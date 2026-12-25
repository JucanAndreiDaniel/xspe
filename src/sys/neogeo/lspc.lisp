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
               *watchdog-frames* *use-brd-fix*)
         (type (simple-array u8 (128)) *vram-marks*)
         (type (simple-array u8 (64)) *pal-marks*))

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
(defvar *vram-marks* (make-array 128 :element-type 'u8 :initial-element 0))
(defvar *pal-marks* (make-array 64 :element-type 'u8 :initial-element 0))
(define-run-variables *vram-marks* *pal-marks*)

(defun lspc-mark-pal-all ()
  (dotimes (i 64) (setf (aref *pal-marks* i) 1))
  nil)

(defun lspc-set-shadow (v)
  (declare (type u8 v))
  (setq *shadow-mode* v)
  (lspc-mark-pal-all)
  nil)

(defun lspc-set-pal-bank (v)
  (declare (type u8 v))
  (setq *pal-bank* v)
  (lspc-mark-pal-all)
  nil)

(defun vram-phys-idx (a)
  "map 16-bit LSPC2 VRAM word address A to word index 0..87FFh"
  (declare (type u16 a))
  (if (< a #x8000) a (logior #x8000 (logand a #x7FF))))

(defun vram-read16 (a)
  (declare (type u16 a))
  (mem-read 16 (+ +vram+ (* 2 (vram-phys-idx a)))))

(defun vram-write16 (a v)
  (declare (type u16 a v))
  (let ((idx (vram-phys-idx a)))
    (declare (type u32 idx))
    (mem-write 16 (+ +vram+ (* 2 idx)) v)
    (when (< idx #x8000)
      (mark-picture-page *vram-marks* 256 idx)))
  nil)

(defun pal-read16 (idx)
  (declare (type u16 idx))
  (mem-read 16 (+ +palram+ (* *pal-bank* #x2000) (* 2 (logand idx #xFFF)))))

(defun pal-write16 (idx v)
  (declare (type u16 idx v))
  (let ((p (logand idx #xFFF)))
    (declare (type u16 p))
    (mem-write 16 (+ +palram+ (* *pal-bank* #x2000) (* 2 p)) v)
    (mark-picture-page *pal-marks* 64 p))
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

;; the picture is ISA.LSPC2:PICTURE (src/isa/lspc2); a line is what VRAM, palette and ROMs have as it begins
(define-layer-rows lspc isa.lspc2:picture
  (vram i (mem-read 16 (+ +vram+ (* 2 i))) :page 256 :marks *vram-marks*)
  (srom i (if (< i *srom-size*) (mem-read 8 (+ +srom+ i)) 0) :still *srom-gen*)
  (slow i (mem-read 16 (+ +vram+ (* 2 (logior #x8000 i)))))
  (crom i (mem-read 32 (+ +crom+ (* i 4)) :le))
  (cfg i (if (= i 0) (ash *crom-size* -7) (ash *srom-size* -5)))
  (colours i (neo-colour-rgb (pal-read16 i)) :page 64 :marks *pal-marks*))

(defun lspc-render-line (y)
  "render visible scanline Y (0..223) through ISA.LSPC2:PICTURE"
  (declare (type u32 y))
  (lspc-line y)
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
  (setq *srom-gen* (wrap 32 (+ *srom-gen* 1)))
  (sched-in +ev-line+ +line-clocks+)
  nil)
