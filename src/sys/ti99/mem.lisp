;;;; mem.lisp - TI-99/4A 16-bit memory map, TMS9918A/SN76489/TMS5220 & TMS9901 CRU wiring.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; TI-99/4A TMS9900 memory map:
;;;;   0000h-1FFFh   8 KiB Console ROM
;;;;   2000h-3FFFh   8 KiB Low Expansion RAM
;;;;   4000h-5FFFh   8 KiB DSR Expansion ROM
;;;;   6000h-7FFFh   8 KiB Banked Cartridge ROM (writes select bank (addr>>1) & 7)
;;;;   8000h-83FFh 256 B   16-bit Scratchpad RAM (mirrored 4x)
;;;;   8400h-87FFh   W     TMS9919 / SN76489 PSG
;;;;   8800h-8BFFh   R     TMS9918A VDP (bit 1=0 Data, bit 1=1 Status)
;;;;   8C00h-8FFFh   W     TMS9918A VDP (bit 1=0 Data, bit 1=1 Control/Address)
;;;;   9000h-93FFh   R     TMS5220 Speech Synthesizer status
;;;;   9400h-97FFh   W     TMS5220 Speech Synthesizer command / FIFO
;;;;   A000h-FFFFh  24 KiB High Expansion RAM

(in-package :sys.ti99)

(declaim (type (simple-array u8 (8)) *ti99-kbd*)
         (type (simple-array u8 (512)) *ti99-cru*))

(defparameter *ti99-kbd* (make-array 8 :element-type 'u8 :initial-element #xFF))
(defparameter *ti99-cru* (make-array 512 :element-type 'u8 :initial-element 0))

(defun ti99-mem-power-on ()
  (dotimes (i 8) (setf (aref *ti99-kbd* i) #xFF))
  (dotimes (i 512) (setf (aref *ti99-cru* i) 0))
  (setq *vdp-irq-en* 1 *kbd-col* 0 *cart-bank* 0)
  nil)

(defun ti99-key-set (col row pressed)
  "set TI-99/4A keyboard matrix key at COL (0..7) ROW (0..7) active-low"
  (declare (type u8 col row pressed))
  (let* ((c (logand col 7))
         (m (ash 1 (logand row 7)))
         (cur (aref *ti99-kbd* c)))
    (declare (type u8 c m cur))
    (setf (aref *ti99-kbd* c)
          (if (/= pressed 0)
              (logand cur (logxor m #xFF))
              (logior cur m))))
  nil)

;;; ---- TMS9900 bus (src/isa/tms9900/bus.lisp): 64 KiB of memory -------------------------------------

;; the cartridge's bank is chosen by the address of a write into it; bit 1 picks the video chip's port.  A word
;; ignores A0 and is its two bytes, the even one first
(defbusmap ti99 (:bits 16 :sizes (8 16) :width 8 :order :be :aligned :even :peek (8) :open #xFF
                 :for ((isa.tms9900::tms9900)))
  (console  #x0000 #x2000 :rom +console-rom+)
  (low      #x2000 #x2000 :ram +low-ram+)
  (dsr      #x4000 #x2000 :rom +dsr-rom+)
  (cart     #x6000 #x2000 :rom +cart-rom+ :from (ash *cart-bank* 13) :wraps *cart-size* :when (> *cart-size* 0))
  (bank     #x6000 #x2000 :write (setq *cart-bank* (logand (ash off -1) 7)) :when (> *cart-size* #x2000))
  (scratch  #x8000 #x0400 :ram +scratch-ram+ :mirror #x100)
  (psg      #x8400 #x0400 :write (sn-write v))
  (vdp-data-r   (:decode #xFC02 #x8800) :read (tms-read-data))
  (vdp-status   (:decode #xFC02 #x8802) :read (tms-read-status))
  (vdp-data-w   (:decode #xFC02 #x8C00) :write (tms-write-data v))
  (vdp-ctrl     (:decode #xFC02 #x8C02) :write (tms-write-ctrl v))
  (speech-in    #x9000 #x0400 :read (tms5220-read-status))
  (speech-out   #x9400 #x0400 :write (tms5220-write v))
  (high     #xA000 #x6000 :ram +high-ram+))

;; a peek of a word is a read of it, the video chip's ports too
(defun ti99-peek16 (addr)
  (declare (type u32 addr))
  (ti99-read16 addr))

;;; ---- the CRU: a space of 4096 bits of its own -----------------------------------------------------

;; 2 is the 9901's /INT from the video chip, 3-10 the keyboard rows of the selected column, 18-20 its number
(defbusmap ti99-cru (:bits 12 :sizes (8) :open 0)
  (vint   #x002 1 :read (logxor (tms-irq-p) 1) :write (setq *vdp-irq-en* (logand v 1)))
  (rows   #x003 8 :read (logand (ash (aref *ti99-kbd* *kbd-col*) (- (the s32 off))) 1))
  (column #x012 3 :write (setq *kbd-col* (dpb (logand v 1) (byte 1 off) *kbd-col*)))
  (bits   #x000 #x1000 :read (logand (ash (aref *ti99-cru* (ash a -3)) (- (the s32 (logand a 7)))) 1)
          :write (setf (aref *ti99-cru* (ash a -3))
                       (dpb (logand v 1) (byte 1 (logand a 7)) (aref *ti99-cru* (ash a -3))))))

;; the names the CPU calls; a map makes its own with the access's size at the end
(defun isa.tms9900::tms9900-cru-read (bit-addr)
  (declare (type u32 bit-addr))
  (ti99-cru-read8 bit-addr))

(defun isa.tms9900::tms9900-cru-write (bit-addr val)
  (declare (type u32 bit-addr) (type u8 val))
  (ti99-cru-write8 bit-addr val)
  nil)
