;;;; mem.lisp - Macintosh Quadra 800 32-bit memory map, cycle clock and MC68040 bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 32-bit Quadra 800 physical address map:
;;;;   $00000000-$007FFFFF  8 MiB DRAM (overlaid by ROM while VIA1 PA4 = 1)
;;;;   $40800000-$40FFFFFF  1 MiB ROM (mirrored)
;;;;   $50F00000-$50F01FFF  VIA1 (6522, 512-byte register stride, IPL 1)
;;;;   $50F02000-$50F03FFF  VIA2 (6522, 512-byte register stride, IPL 2)
;;;;   $50F04000-$50F05FFF  Z8530 SCC serial stub
;;;;   $50F10000-$50F10FFF  NCR 53C96 SCSI stub
;;;;   $F9000000-$F90FFFFF  DAFB 1 MiB VRAM
;;;;   $F9800000-$F98003FF  DAFB control and RAMDAC CLUT registers

(in-package :sys.mac)

(defun q8-cycles (n)
  "advance the 33 MHz MC68040 clock by N cycles, stepping VIA1/VIA2 timers and display scanlines"
  (declare (type u32 n))
  (setq *cycles* (wrap 64 (+ *cycles* n)))
  (via-tick n)
  (let ((lc (+ *line-cycle* n)))
    (declare (type u32 lc))
    (loop while (>= lc +cycles-per-line+) do
      (setq lc (- lc +cycles-per-line+))
      (let ((next (+ *scanline* 1)))
        (declare (type u16 next))
        (cond
          ((= next +active-lines+)
           (setq *scanline* next)
           ;; 60 Hz VBlank raises VIA1 CA1 (IPL 1) and DAFB VBlank -> VIA2 CA1 (IPL 2)
           (via-raise-ifr 0 +via-irq-ca1+)
           (when (/= (logand *dafb-ctrl* 2) 0)
             (setq *dafb-irq* 1)
             (via-raise-ifr 1 +via-irq-ca1+)))
          ((>= next +lines-per-frame+)
           (setq *scanline* 0
                 *frames* (wrap 64 (+ *frames* 1))
                 *frame-done* 1)
           (dafb-render-frame)
           (q8-frame))
          (t
           (setq *scanline* next)))))
    (setq *line-cycle* lc))
  nil)

;; the DAFB takes an aligned 32-bit access whole and every other one byte by byte, high byte first
(defun q8-dafb-read (off bytes)
  (declare (type u32 off bytes))
  (if (and (= bytes 4) (= (logand off 3) 0))
      (dafb-read32 off)
      (let ((r 0))
        (declare (type u32 r))
        (dotimes (i bytes)
          (let ((w (dafb-read32 (+ off i))))
            (declare (type u32 w))
            (setq r (wrap 32 (logior (ash r 8) (logand (ash w (- (* 8 (- 3 (logand (+ off i) 3))))) #xFF))))))
        r)))

(defun q8-dafb-write (off bytes v)
  (declare (type u32 off bytes v))
  (if (and (= bytes 4) (= (logand off 3) 0))
      (dafb-write32 off v)
      (dotimes (i bytes)
        (dafb-write32 (+ off i) (logand (ash v (- (* 8 (- bytes 1 i)))) #xFF))))
  nil)

(defbusmap q8 (:sizes (8 16 32) :order :be :peek (8)
               :default (:read (progn (setq *unmapped* (wrap 32 (+ *unmapped* bytes))) 0)
                         :write (setq *unmapped* (wrap 32 (+ *unmapped* bytes)))
                         :peek 0))
  ;; while VIA1 PA4 is set the ROM lies over the DRAM for reads
  (boot     #x00000000 #x800000 :rom +rom+ :limit *rom-size* :when (= *rom-overlay* 1))
  (ram      #x00000000 #x800000 :ram +ram+ :limit *ram-size*)
  (rom      #x40800000 #x800000 :rom +rom+ :wraps *rom-size* :width 8 :when (> *rom-size* 0))
  (rom-none #x40800000 #x800000 :read 0 :width 8)
  (via1     #x50F00000 #x2000 :read (via-read8 0 (logand (ash off -9) #x0F))
                              :write (via-write8 0 (logand (ash off -9) #x0F) v) :width 8 :share 100)
  (via2     #x50F02000 #x2000 :read (via-read8 1 (logand (ash off -9) #x0F))
                              :write (via-write8 1 (logand (ash off -9) #x0F) v) :width 8 :share 100)
  (scc      #x50F04000 #x2000 :read #x04 :write :ignored :width 8 :share 1) ; status: TX buffer empty
  (scsi     #x50F10000 #x1000 :read 0 :write :ignored :width 8 :share 1)    ; NCR 53C96
  (vram     #xF9000000 #x100000 :ram +vram+)
  (dafb     #xF9800000 #x400 :read q8-dafb-read :write q8-dafb-write :quiet t :share 100))

(defun q8-peek16 (a)
  (declare (type u32 a))
  (logior (ash (q8-peek8 a) 8)
          (q8-peek8 (wrap 32 (+ a 1)))))

(defun q8-peek32 (a)
  (declare (type u32 a))
  (logior (ash (q8-peek16 a) 16)
          (q8-peek16 (wrap 32 (+ a 2)))))

;;; ---- M68K bus callbacks (src/isa/m68k/bus.lisp) -------------------------------------

(defun m68k-bus-read8 (a)
  (declare (type u32 a))
  (q8-cycles +bus-clocks+)
  (q8-read8 a))

(defun m68k-bus-read16 (a)
  (declare (type u32 a))
  (q8-cycles +bus-clocks+)
  (q8-read16 a))

(defun m68k-bus-read32 (a)
  (declare (type u32 a))
  (q8-cycles +bus-clocks+)
  (q8-read32 a))

(defun m68k-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (q8-cycles +bus-clocks+)
  (q8-write8 a v)
  nil)

(defun m68k-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (q8-cycles +bus-clocks+)
  (q8-write16 a v)
  nil)

(defun m68k-bus-write32 (a v)
  (declare (type u32 a v))
  (q8-cycles +bus-clocks+)
  (q8-write32 a v)
  nil)

(defun m68k-bus-peek16 (a)
  (declare (type u32 a))
  (q8-peek16 a))

(defun m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec) (ignore level))
  ;; Macintosh VIA1 (IPL 1) and VIA2 (IPL 2) use autovectors (25 and 26); guest clears IFR
  (if (= ivec +ivec-autovector+) +ivec-autovector+ ivec))
