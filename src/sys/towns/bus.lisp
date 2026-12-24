;;;; bus.lisp - FM Towns Marty physical memory map and IA-32 bus/paging hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#1259): this machine's bus, its regions tested in code. Wanted: DEFBUSMAP.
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

(defun phys-rd8 (pa)
  (declare (type u32 pa))
  (cond
    ((< pa +ram-size+) (aref *ram* pa))
    ((and (>= pa +vram-base+) (< pa (+ +vram-base+ +vram-size+)))
     (aref *vram* (- pa +vram-base+)))
    ((and (>= pa +sram-base+) (< pa (+ +sram-base+ +sram-size+)))
     (aref *sram* (- pa +sram-base+)))
    ((and (>= pa +font-base+) (< pa (+ +font-base+ +font-size+)))
     (aref *font-rom* (- pa +font-base+)))
    ((and (>= pa +cmos-base+) (< pa (+ +cmos-base+ +cmos-size+)))
     (aref *cmos* (- pa +cmos-base+)))
    ((or (= (logand pa #xFFFFF000) +wave-base+) (= (logand pa #xFFFFF000) +wave-marty-base+))
     (rf5c68-mem-read (logand pa #xFFF)))
    ((>= pa +sysrom-base+)
     (aref *sys-rom* (- pa +sysrom-base+)))
    (t
     (setq *unmapped-reads* (+ *unmapped-reads* 1))
     #xFF)))

(defun phys-wr8 (pa v)
  (declare (type u32 pa) (type u8 v))
  (cond
    ((< pa +ram-size+) (setf (aref *ram* pa) v))
    ((and (>= pa +vram-base+) (< pa (+ +vram-base+ +vram-size+)))
     (setf (aref *vram* (- pa +vram-base+)) v))
    ((and (>= pa +sram-base+) (< pa (+ +sram-base+ +sram-size+)))
     (setf (aref *sram* (- pa +sram-base+)) v))
    ((and (>= pa +cmos-base+) (< pa (+ +cmos-base+ +cmos-size+)))
     (setf (aref *cmos* (- pa +cmos-base+)) v))
    ((or (= (logand pa #xFFFFF000) +wave-base+) (= (logand pa #xFFFFF000) +wave-marty-base+))
     (towns-audio-catch-up)
     (rf5c68-mem-write (logand pa #xFFF) v))
    ((or (and (>= pa +font-base+) (< pa (+ +font-base+ +font-size+)))
         (>= pa +sysrom-base+))
     nil)
    (t
     (setq *unmapped-writes* (+ *unmapped-writes* 1))))
  nil)

(defun phys-read (pa size)
  "Read SIZE bytes (1, 2 or 4, little-endian) from physical address PA."
  (declare (type u32 pa) (type u8 size))
  (cond
    ((= size 1) (phys-rd8 pa))
    ((= size 2) (logior (phys-rd8 pa) (ash (phys-rd8 (wrap 32 (+ pa 1))) 8)))
    (t (logior (phys-rd8 pa)
               (ash (phys-rd8 (wrap 32 (+ pa 1))) 8)
               (ash (phys-rd8 (wrap 32 (+ pa 2))) 16)
               (ash (phys-rd8 (wrap 32 (+ pa 3))) 24)))))

(defun phys-write (pa size v)
  "Write SIZE bytes (1, 2 or 4, little-endian) V to physical address PA."
  (declare (type u32 pa v) (type u8 size))
  (phys-wr8 pa (logand v #xFF))
  (when (>= size 2)
    (phys-wr8 (wrap 32 (+ pa 1)) (logand (ash v -8) #xFF)))
  (when (= size 4)
    (phys-wr8 (wrap 32 (+ pa 2)) (logand (ash v -16) #xFF))
    (phys-wr8 (wrap 32 (+ pa 3)) (logand (ash v -24) #xFF)))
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
            (setq v (logior v (ash (phys-rd8 (wrap 32 pa)) (* i 8)))))))
      (phys-read (wrap 32 a) size)))

(defun lin-write (a size v)
  "Write SIZE bytes V to linear address A (translating via CR0.PG when paging is active)."
  (declare (type u64 a) (type u8 size) (type u32 v))
  (if (logbitp 31 (i386-cr0 *cpu*))
      (dotimes (i size)
        (let ((pa (i386-xlate *cpu* (wrap 32 (+ a i)) +acc-write+)))
          (declare (type u64 pa))
          (when (= pa +no-phys+) (return))
          (phys-wr8 (wrap 32 pa) (logand (ash v (- (* i 8))) #xFF))))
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
