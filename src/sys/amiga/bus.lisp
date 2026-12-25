;;;; bus.lisp - Amiga 500 24-bit memory map and m68k bus hooks (XSPE_M68K_BUS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.amiga)

(declaim (type u64 *ami-unmapped*)
         (type u8 *kick-loaded*))
(defparameter *ami-unmapped* 0)
(defparameter *kick-loaded* 0)

(defun bus-reset ()
  (setq *ami-unmapped* 0)
  nil)

;; what nothing decodes: counted, and a read gives 0
(defun ami-unmapped ()
  (setq *ami-unmapped* (+ *ami-unmapped* 1))
  0)

;; the custom chips take a word; a byte write is counted as unmapped (today's bus: it is lost)
(defun ami-custom-write (off bytes v)
  (declare (type u32 off bytes) (type u16 v))
  (if (= bytes 2) (custom-write16 (logand off #x1FE) v) (ami-unmapped))
  nil)

;; CIA-A is on the low byte of a word and CIA-B on the high one; chip RAM is +CHIP-SIZE+ long
(defbusmap ami-map (:bits 24 :sizes (8 16) :order :be :aligned :even :default (:read (ami-unmapped) :write (ami-unmapped)))
  (overlay #x000000 #x040000 :rom +kick-rom+ :when (and (= *ciaa-ovl* 1) (= *kick-loaded* 1)))
  (chip    #x000000 #x100000 :ram +chip-ram+ :after-write (denise-mark-chip off))
  (slow    #xC00000 #x080000 :ram +slow-ram+)
  (kick    #xF80000 #x080000 :rom +kick-rom+)
  (kick-w  #xF80000 #x080000 :write :ignored)
  (ciaa    #xBFE000 #x001000 :read (cia-read8 0 (logand (ash a -8) #xF))
                             :write (cia-write8 0 (logand (ash a -8) #xF) (ldb (byte 8 0) v)))
  (ciab    #xBFD000 #x001000 :read (ash (cia-read8 1 (logand (ash a -8) #xF)) (* 8 (- bytes 1)))
                             :write (cia-write8 1 (logand (ash a -8) #xF) (ldb (byte 8 (* 8 (- bytes 1))) v)))
  (custom  #xDFF000 #x001000 :read (ash (custom-read16 (logand off #x1FE)) (- (* 8 (- 2 bytes (logand off 1)))))
                             :write ami-custom-write))

;; a peek of memory has no effect and sees no overlay; elsewhere it is a read (the CIAs' and the counter's effects)
(defbusmap ami-mem-peek (:bits 24 :sizes (8 16) :order :be :access :ro :aligned :even :default (:read (ami-read16 a)))
  (chip #x000000 #x100000 :ram +chip-ram+)
  (slow #xC00000 #x080000 :ram +slow-ram+)
  (kick #xF80000 #x080000 :rom +kick-rom+))

(defun ami-read8 (addr)
  (declare (type u32 addr))
  (ami-map-read8 addr))

(defun ami-write8 (addr v)
  (declare (type u32 addr) (type u8 v))
  (ami-map-write8 addr v))

(defun ami-read16 (addr)
  (declare (type u32 addr))
  (ami-map-read16 addr))

(defun ami-write16 (addr v)
  (declare (type u32 addr) (type u16 v))
  (ami-map-write16 addr v))

(defun ami-read32 (addr)
  (declare (type u32 addr))
  (logior (ash (ami-read16 addr) 16) (ami-read16 (wrap 32 (+ addr 2)))))

(defun ami-write32 (addr v)
  (declare (type u32 addr v))
  (ami-write16 addr (ldb (byte 16 16) v))
  (ami-write16 (wrap 32 (+ addr 2)) (ldb (byte 16 0) v))
  nil)

(defun ami-peek16 (addr)
  (declare (type u32 addr))
  (ami-mem-peek-read16 addr))

(defun ami-peek32 (addr)
  (declare (type u32 addr))
  (logior (ash (ami-peek16 addr) 16) (ami-peek16 (wrap 32 (+ addr 2)))))

;;; ---- XSPE_M68K_BUS hooks -------------------------------------------------------------------

(defun m68k-bus-read8 (a)
  (declare (type u32 a))
  (let ((v (ami-read8 a)))
    (declare (type u8 v))
    (ami-cycles +bus-clocks+)
    v))

(defun m68k-bus-read16 (a)
  (declare (type u32 a))
  (let ((v (ami-read16 a)))
    (declare (type u16 v))
    (ami-cycles +bus-clocks+)
    v))

(defun m68k-bus-read32 (a)
  (declare (type u32 a))
  (let ((hi (m68k-bus-read16 a))
        (lo (m68k-bus-read16 (wrap 32 (+ a 2)))))
    (declare (type u16 hi lo))
    (logior (ash hi 16) lo)))

(defun m68k-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (ami-write8 a v)
  (ami-cycles +bus-clocks+)
  nil)

(defun m68k-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (ami-write16 a v)
  (ami-cycles +bus-clocks+)
  nil)

(defun m68k-bus-write32 (a v)
  (declare (type u32 a v))
  (m68k-bus-write16 a (ash v -16))
  (m68k-bus-write16 (wrap 32 (+ a 2)) (logand v #xFFFF))
  nil)

(defun m68k-bus-peek16 (a)
  (declare (type u32 a))
  (ami-peek16 a))

(defun m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec) (ignore level ivec))
  +ivec-autovector+)
