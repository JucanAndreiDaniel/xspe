;;;; bus.lisp - FM Towns Marty physical memory map and IA-32 bus/paging hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Physical map:
;;;;   00000000h..003FFFFFh  4 MiB main RAM
;;;;   80000000h..8007FFFFh  512 KiB Graphics VRAM (Layer 0 + Layer 1)
;;;;   81000000h..8101FFFFh  128 KiB Sprite RAM
;;;;   C2000000h..C203FFFFh  256 KiB Font ROM
;;;;   C2180000h..C2180FFFh  4 KiB CMOS NVRAM
;;;;   C2200000h..C2200FFFh  the PCM's wave RAM, a bank of 4 KiB; the Marty's 24-bit bus has it at 00F80000h too
;;;;   FFFC0000h..FFFFFFFFh  256 KiB System ROM (including FFFE0000h trap page)

(in-package :sys.towns)

(declaim (type (simple-array u8 (#x400000)) *ram*)
         (type (simple-array u8 (#x40000)) *font-rom*)
         (type (simple-array u8 (#x1000)) *cmos*)
         (type (simple-array u8 (#x40000)) *sys-rom*)
         (type u32 *code-gen*))

(defparameter *ram* (make-array #x400000 :element-type 'u8 :initial-element 0))
(defparameter *font-rom* (make-array #x40000 :element-type 'u8 :initial-element 0))
(defparameter *cmos* (make-array #x1000 :element-type 'u8 :initial-element 0))
(defparameter *sys-rom* (make-array #x40000 :element-type 'u8 :initial-element 0))
(defparameter *code-gen* 1)

(defun bus-reset ()
  (dotimes (i +ram-size+) (setf (aref *ram* i) 0))
  (dotimes (i +cmos-size+) (setf (aref *cmos* i) 0))
  (setq *code-gen* (wrap 32 (+ *code-gen* 1)))
  (when (= *code-gen* 0) (setq *code-gen* 1))
  nil)

(defmacro towns-arr-read (arr off bytes)
  "Little-endian BYTES (1, 2 or 4) read from byte array ARR at OFF (in-bounds by DEFBUSMAP)."
  (if (= bytes 1)
      `(aref ,arr ,off)
      `(let ((o ,off))
         (declare (type u32 o))
         ,(if (= bytes 2)
              `(logior (aref ,arr o) (ash (aref ,arr (+ o 1)) 8))
              `(logior (aref ,arr o) (ash (aref ,arr (+ o 1)) 8)
                       (ash (aref ,arr (+ o 2)) 16) (ash (aref ,arr (+ o 3)) 24))))))

(defmacro towns-arr-write (arr off bytes v)
  "Little-endian BYTES (1, 2 or 4) write of V into byte array ARR at OFF (in-bounds by DEFBUSMAP)."
  (if (= bytes 1)
      `(setf (aref ,arr ,off) (logand ,v #xFF))
      `(let ((o ,off))
         (declare (type u32 o))
         ,(if (= bytes 2)
              `(setf (aref ,arr o) (logand ,v #xFF)
                     (aref ,arr (+ o 1)) (logand (ash ,v -8) #xFF))
              `(setf (aref ,arr o) (logand ,v #xFF)
                     (aref ,arr (+ o 1)) (logand (ash ,v -8) #xFF)
                     (aref ,arr (+ o 2)) (logand (ash ,v -16) #xFF)
                     (aref ,arr (+ o 3)) (logand (ash ,v -24) #xFF))))))

(defun towns-unmapped-read (bytes)
  (declare (type u8 bytes))
  (setq *unmapped-reads* (+ *unmapped-reads* bytes))
  (case bytes (1 #xFF) (2 #xFFFF) (t #xFFFFFFFF)))

(defun towns-unmapped-write (bytes)
  (declare (type u8 bytes))
  (setq *unmapped-writes* (+ *unmapped-writes* bytes))
  nil)

;; bytes in Lisp arrays; DEFBUSMAP composes 16/32-bit LE reads/writes in one decode and splits crossings and 8-bit wave RAM
(defbusmap phys (:bits 32 :sizes (8 16 32) :order :le
                 :default (:read (towns-unmapped-read bytes) :write (towns-unmapped-write bytes)))
  (ram    #x00000000 #x00400000 :read (towns-arr-read *ram* off bytes) :write (towns-arr-write *ram* off bytes v) :share 900000)
  (vram   #x80000000 #x00080000 :read (towns-arr-read *vram* off bytes) :write (towns-arr-write *vram* off bytes v) :share 100000)
  (sram   #x81000000 #x00020000 :read (towns-arr-read *sram* off bytes) :write (towns-arr-write *sram* off bytes v) :share 20000)
  (font   #xC2000000 #x00040000 :read (towns-arr-read *font-rom* off bytes) :write :ignored)
  (cmos   #xC2180000 #x00001000 :read (towns-arr-read *cmos* off bytes) :write (towns-arr-write *cmos* off bytes v))
  (wave   #xC2200000 #x00001000 :width 8 :read (rf5c68-mem-read off) :write (towns-wave-write off v))
  (wave24 #x00F80000 #x00001000 :width 8 :read (rf5c68-mem-read off) :write (towns-wave-write off v))
  (sysrom #xFFFC0000 #x00040000 :read (towns-arr-read *sys-rom* off bytes) :write :ignored))

(defun phys-read (pa size)
  "Read SIZE bytes (1, 2 or 4, little-endian) from physical address PA."
  (declare (type u32 pa) (type u8 size))
  (case size (1 (phys-read8 pa)) (2 (phys-read16 pa)) (t (phys-read32 pa))))

(defun phys-write (pa size v)
  "Write SIZE bytes (1, 2 or 4, little-endian) V to physical address PA."
  (declare (type u32 pa v) (type u8 size))
  (case size (1 (phys-write8 pa (logand v #xFF))) (2 (phys-write16 pa (logand v #xFFFF))) (t (phys-write32 pa v)))
  nil)

(defun lin-read (a size)
  "Read SIZE bytes from linear address A (translating via CR0.PG when paging is active)."
  (declare (type u64 a) (type u8 size))
  (if (logbitp 31 (i386-cr0 *cpu*))
      (let ((v 0))
        (declare (type u32 v))
        (dotimes (i size v)
          (let ((pa (i386-xlate *cpu* (wrap 32 (+ a i)) 0)))
            (declare (type u64 pa))
            (when (= pa +no-phys+) (return 0))
            (setq v (logior v (ash (phys-read8 (wrap 32 pa)) (* i 8)))))))
      (phys-read (wrap 32 a) size)))

(defun lin-write (a size v)
  "Write SIZE bytes V to linear address A (translating via CR0.PG when paging is active)."
  (declare (type u64 a) (type u8 size) (type u32 v))
  (if (logbitp 31 (i386-cr0 *cpu*))
      (dotimes (i size)
        (let ((pa (i386-xlate *cpu* (wrap 32 (+ a i)) +acc-write+)))
          (declare (type u64 pa))
          (when (= pa +no-phys+) (return))
          (phys-write8 (wrap 32 pa) (logand (ash v (- (* i 8))) #xFF))))
      (phys-write (wrap 32 a) size v))
  nil)

(defun towns-peek32 (a)
  (declare (type u32 a))
  (phys-read a 4))

;;; ---- IA-32 bus and system hooks (in package ISA.I386) -----------------------------------

(in-package :isa.i386)

(defun i386-bus-read8 (a) (declare (type u32 a)) (sys.towns:lin-read a 1))
(defun i386-bus-read16 (a) (declare (type u32 a)) (sys.towns:lin-read a 2))
(defun i386-bus-read32 (a) (declare (type u32 a)) (sys.towns:lin-read a 4))
(defun i386-bus-read64 (a)
  (declare (type u32 a))
  (logior (sys.towns:lin-read a 4)
          (ash (sys.towns:lin-read (wrap 32 (+ a 4)) 4) 32)))

(defun i386-bus-write8 (a v) (declare (type u32 a) (type u8 v)) (sys.towns:lin-write a 1 v))
(defun i386-bus-write16 (a v) (declare (type u32 a) (type u16 v)) (sys.towns:lin-write a 2 v))
(defun i386-bus-write32 (a v) (declare (type u32 a) (type u32 v)) (sys.towns:lin-write a 4 v))
(defun i386-bus-write64 (a v)
  (declare (type u32 a) (type u64 v))
  (sys.towns:lin-write a 4 (wrap 32 v))
  (sys.towns:lin-write (wrap 32 (+ a 4)) 4 (bit-field v 32 32)))

(defun i386-lread (cpu w a)
  (declare (type i386 cpu) (type u8 w) (type u64 a) (ignorable cpu))
  (sys.towns:lin-read a (ash w -3)))

(defun i386-lwrite (cpu w a v)
  (declare (type i386 cpu) (type u8 w) (type u64 a) (type u32 v) (ignorable cpu))
  (sys.towns:lin-write a (ash w -3) v)
  nil)

(defun i386-phys-read32 (pa)
  (declare (type u64 pa))
  (sys.towns:phys-read (wrap 32 pa) 4))

(defun i386-phys-read64 (pa)
  (declare (type u64 pa))
  (logior (sys.towns:phys-read (wrap 32 pa) 4)
          (ash (sys.towns:phys-read (wrap 32 (+ pa 4)) 4) 32)))

(defun i386-phys-write32 (pa v)
  (declare (type u64 pa) (type u32 v))
  (sys.towns:phys-write (wrap 32 pa) 4 v)
  nil)

(defun x86-tsc (cpu)
  (declare (type i386 cpu) (ignorable cpu))
  sys.towns:*ticks*)

(defun i386-code-version (cpu lin)
  (declare (type i386 cpu) (type u64 lin))
  (let ((pa (if (logbitp 31 (i386-cr0 cpu))
                (i386-xlate cpu lin +acc-fetch+)
                (wrap 32 lin))))
    (declare (type u64 pa))
    (if (= pa +no-phys+)
        0
        (logior (ash (ash pa -12) 32) sys.towns::*code-gen*))))
