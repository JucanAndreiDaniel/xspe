;;;; mem.lisp - 3DO 32-bit memory map, cycle clock and ARM60 (XSPE_A32_BUS) bus callbacks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The ARM60 runs big-endian [3DOKIT]: a word's first byte is its most significant
;;;; one, in memory and in the ASICs' registers. LDR from an address off a word
;;;; boundary rotates as the a32 model does (little-endian form) *(unverified)*.
;;;;
;;;; 3DO physical address map:
;;;;   $00000000-$001FFFFF  2 MiB DRAM (boot ROM overlay when *ROM-OVERLAY* = 1)
;;;;   $00200000-$002FFFFF  1 MiB VRAM
;;;;   $03000000-$030FFFFF  1 MiB BIOS ROM1
;;;;   $03140000-$0315FFFF  32 KiB NVRAM (byte on 4-byte word stride)
;;;;   $03300000-$033FFFFF  MADAM ASIC registers
;;;;   $03400000-$034FFFFF  CLIO ASIC registers

(in-package :sys.threedo)

(defun td-cycles (n)
  "advance the 12.5 MHz ARM60 clock by N cycles, stepping CLIO timers and scanlines"
  (declare (type u32 n))
  (setq *cycles* (wrap 64 (+ *cycles* n)))
  (clio-tick n)
  (let ((lc (+ *line-cycle* n)))
    (declare (type u32 lc))
    (loop while (>= lc +cycles-per-line+) do
      (setq lc (- lc +cycles-per-line+))
      (let ((next (+ *scanline* 1)))
        (declare (type u16 next))
        (cond
          ((= next +active-lines+)
           (setq *scanline* next)
           (clio-raise-int0 +int0-v0+))
          ((>= next +lines-per-frame+)
           (setq *scanline* 0
                 *frames* (wrap 64 (+ *frames* 1))
                 *frame-done* 1)
           (vdl-render-frame)
           (td-frame)
           (clio-raise-int0 +int0-v1+))
          (t
           (setq *scanline* next)))))
    (setq *line-cycle* lc))
  nil)

;; The boot ROM lies over DRAM while the overlay holds, for reads alone. NVRAM has a byte every four: an
;; access of 32 bits there is one of that byte. An ASIC register read narrower than 32 bits is a byte lane,
;; the lowest address the register's highest byte.
(defbusmap td-map (:bits 32 :sizes (8 16 32) :order :be :aligned t :peek ((8 td-peek8) (32 td-map-peek32))
                   :default (:read (progn (setq *unmapped* (wrap 32 (+ *unmapped* 1))) 0)
                             :write (setq *unmapped* (wrap 32 (+ *unmapped* 1)))
                             :peek 0))
  (overlay #x00000000 #x100000000 :rom +rom+ :limit *rom-size* :when (= *rom-overlay* 1))
  (dram    #x00000000 #x00200000 :ram +dram+)
  (vram    #x00200000 #x00100000 :ram +vram+)
  (rom     #x03000000 #xFD000000 :rom +rom+ :limit *rom-size*)
  (nvram   #x03140000 #x00020000 :read (mem-read 8 (+ +nvram+ (ash off -2)))
                                 :write (mem-write 8 (+ +nvram+ (ash off -2)) (logand v #xFF)) :quiet t)
  (madam   #x03300000 #x00100000 :read (ash (madam-read32 off) (- (* 8 (- 4 bytes (logand a 3)))))
                                 :write (madam-write32 off v) :quiet t)
  (clio    #x03400000 #x00100000 :read (ash (clio-read32 off) (- (* 8 (- 4 bytes (logand a 3)))))
                                 :write (clio-write32 off v) :quiet t))

(defun td-peek32 (a)
  "side-effect-free big-endian 32-bit read from 3DO physical address A"
  (declare (type u32 a))
  (td-map-peek32 (logand a #xFFFFFFFC)))

;; 16 and 32 bits are aligned down; 16 bits are two bytes, each decoded again
(defun td-read8 (a)
  (declare (type u32 a))
  (td-map-read8 a))

(defun td-read16 (a)
  (declare (type u32 a))
  (let ((al (logand a #xFFFFFFFE)))
    (declare (type u32 al))
    (logior (ash (td-read8 al) 8)
            (td-read8 (+ al 1)))))

(defun td-read32 (a)
  (declare (type u32 a))
  (td-map-read32 (logand a #xFFFFFFFC)))

(defun td-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (td-map-write8 a v)
  nil)

(defun td-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (let ((al (logand a #xFFFFFFFE)))
    (declare (type u32 al))
    (td-write8 al (logand (ash v -8) #xFF))
    (td-write8 (+ al 1) (logand v #xFF)))
  nil)

(defun td-write32 (a v)
  (declare (type u32 a v))
  (td-map-write32 (logand a #xFFFFFFFC) v)
  nil)

;;; ---- ARM60 bus callbacks (src/isa/a32/bus.lisp) -------------------------------------

(defun arm-bus-read8 (a)
  (declare (type u32 a))
  (td-cycles +bus-clocks+)
  (td-read8 a))

(defun arm-bus-read16 (a)
  (declare (type u32 a))
  (td-cycles +bus-clocks+)
  (td-read16 a))

(defun arm-bus-read32 (a)
  (declare (type u32 a))
  (td-cycles +bus-clocks+)
  (td-read32 a))

(defun arm-bus-read64 (a)
  (declare (type u32 a))
  (td-cycles (* 2 +bus-clocks+))
  (logior (td-read32 a) (ash (td-read32 (wrap 32 (+ a 4))) 32)))

(defun arm-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (td-cycles +bus-clocks+)
  (td-write8 a v)
  nil)

(defun arm-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (td-cycles +bus-clocks+)
  (td-write16 a v)
  nil)

(defun arm-bus-write32 (a v)
  (declare (type u32 a v))
  (td-cycles +bus-clocks+)
  (td-write32 a v)
  nil)

(defun arm-bus-write64 (a v)
  (declare (type u32 a) (type u64 v))
  (td-cycles (* 2 +bus-clocks+))
  (td-write32 a (wrap 32 v))
  (td-write32 (wrap 32 (+ a 4)) (wrap 32 (ash v -32)))
  nil)
