;;;; bus.lisp - Atari Jaguar 24-bit memory map and m68k bus hooks (XSPE_M68K_BUS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.jaguar)

(declaim (type u64 *jag-unmapped*)
         (type u8 *boot-loaded*))
(defparameter *jag-unmapped* 0)
(defparameter *boot-loaded* 0)

(defun bus-reset ()
  (setq *jag-unmapped* 0)
  nil)

;; what nothing decodes: counted, and a read gives 0
(defun jag-unmapped ()
  (setq *jag-unmapped* (+ *jag-unmapped* 1))
  0)

;; the GPU's and DSP's SRAM take a byte of their own; a word there, and a byte elsewhere in TOM or JERRY, is a word
;; of the chip (a byte with the other half zero)
(defun jag-gpu-write (off bytes v)
  (declare (type u32 off bytes) (type u16 v))
  (if (= bytes 1) (gpu-sram-w8 off v) (tom-write16 (+ #x3000 off) v))
  nil)

(defun jag-dsp-write (off bytes v)
  (declare (type u32 off bytes) (type u16 v))
  (if (= bytes 1) (jerry-sram-w8 off v) (jerry-write16 (+ #xB000 off) v))
  nil)

;; the DRAM is +DRAM-SIZE+ long, cartridge and boot ROM lie where their memory does; TOM's and JERRY's words give
;; a byte its half by the address
(defbusmap jag-map (:bits 24 :sizes (8 16) :order :be :aligned :even :peek ((16 jag-map-peek16))
                    :default (:read (jag-unmapped) :write (jag-unmapped) :peek (jag-read16 a)))
  (overlay #x000000 #x020000 :rom +boot-base+ :when (and (= (logand *memcon1* 1) 0) (= *boot-loaded* 1)))
  (dram    #x000000 #x200000 :ram +dram-base+)
  (cart    #x800000 #x600000 :rom +cart-base+)
  (cart-w  #x800000 #x600000 :write :ignored)
  (boot    #xE00000 #x020000 :rom +boot-base+)
  (boot-w  #xE00000 #x020000 :write :ignored)
  (gpu     #xF03000 #x001000 :read (ash (tom-read16 (logand a #xFFFE)) (- (* 8 (- 2 bytes (logand a 1)))))
                             :write jag-gpu-write)
  (dsp     #xF1B000 #x002000 :read (ash (jerry-read16 (logand a #xFFFE)) (- (* 8 (- 2 bytes (logand a 1)))))
                             :write jag-dsp-write)
  (tom     #xF00000 #x010000 :read (ash (tom-read16 (logand a #xFFFE)) (- (* 8 (- 2 bytes (logand a 1)))))
                             :write (tom-write16 (logand a #xFFFE) (ash v (* 8 (- 2 bytes (logand a 1))))))
  (jerry   #xF10000 #x010000 :read (ash (jerry-read16 (logand a #xFFFE)) (- (* 8 (- 2 bytes (logand a 1)))))
                             :write (jerry-write16 (logand a #xFFFE) (ash v (* 8 (- 2 bytes (logand a 1)))))))

(defun jag-read8 (addr)
  (declare (type u32 addr))
  (jag-map-read8 addr))

(defun jag-write8 (addr v)
  (declare (type u32 addr) (type u8 v))
  (jag-map-write8 addr v))

(defun jag-read16 (addr)
  (declare (type u32 addr))
  (jag-map-read16 addr))

(defun jag-write16 (addr v)
  (declare (type u32 addr) (type u16 v))
  (jag-map-write16 addr v))

(defun jag-read32 (addr)
  (declare (type u32 addr))
  (logior (ash (jag-read16 addr) 16) (jag-read16 (wrap 32 (+ addr 2)))))

(defun jag-write32 (addr v)
  (declare (type u32 addr v))
  (jag-write16 addr (ldb (byte 16 16) v))
  (jag-write16 (wrap 32 (+ addr 2)) (ldb (byte 16 0) v))
  nil)

(defun jag-peek16 (addr)
  (declare (type u32 addr))
  (jag-map-peek16 addr))

(defun jag-peek32 (addr)
  (declare (type u32 addr))
  (logior (ash (jag-peek16 addr) 16) (jag-peek16 (wrap 32 (+ addr 2)))))

;;; ---- XSPE_M68K_BUS hooks -------------------------------------------------------------------

(defun m68k-bus-read8 (a)
  (declare (type u32 a))
  (let ((v (jag-read8 a)))
    (declare (type u8 v))
    (jag-cycles +bus-clocks+)
    v))

(defun m68k-bus-read16 (a)
  (declare (type u32 a))
  (let ((v (jag-read16 a)))
    (declare (type u16 v))
    (jag-cycles +bus-clocks+)
    v))

(defun m68k-bus-read32 (a)
  (declare (type u32 a))
  (let ((hi (m68k-bus-read16 a))
        (lo (m68k-bus-read16 (wrap 32 (+ a 2)))))
    (declare (type u16 hi lo))
    (logior (ash hi 16) lo)))

(defun m68k-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (jag-write8 a v)
  (jag-cycles +bus-clocks+)
  nil)

(defun m68k-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (jag-write16 a v)
  (jag-cycles +bus-clocks+)
  nil)

(defun m68k-bus-write32 (a v)
  (declare (type u32 a v))
  (m68k-bus-write16 a (ash v -16))
  (m68k-bus-write16 (wrap 32 (+ a 2)) (logand v #xFFFF))
  nil)

(defun m68k-bus-peek16 (a)
  (declare (type u32 a))
  (jag-peek16 a))

(defun m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec) (ignore level ivec))
  +tom-vector+)
