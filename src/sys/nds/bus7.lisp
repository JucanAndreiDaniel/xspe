;;;; bus7.lisp - the ARM7's memory map, and the CPUs' accesses: the ARM9's (bus.lisp) or the ARM7's while it runs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The ARM7 that runs its program (arm7cpu.lisp) reads and writes through
;;;; its own map (GBATEK "DS Memory Map" *(unverified)*, [MELONDS]
;;;; src/NDS.cpp's ARM7Read and ARM7Write):
;;;;
;;;;   00000000h  its BIOS, 16 KiB: in lle the user's image (coldboot.lisp),
;;;;              read by its own code; else no image (the HLE BIOS7 is
;;;;              not code), its data reads 0
;;;;   02000000h  main memory, 4 MiB, mirrored to 02FFFFFFh (the ARM9's)
;;;;   03000000h  the shared work RAM as WRAMCNT gives the ARM7 its share: none
;;;;              (0: its own work RAM there instead), the first 16 KiB (1), the
;;;;              second (2), 32 KiB (3), mirrored to 037FFFFFh
;;;;   03800000h  its own work RAM, 64 KiB, mirrored to 03FFFFFFh
;;;;   04000000h  its registers (io7.lisp); 04800000h the Wi-Fi's: 0
;;;;   06000000h  VRAM's banks C and D while VRAMCNT gives them to it
;;;;              (vram.lisp's VRAM7-ADDR), mirrored to 06FFFFFFh
;;;;   08000000h  the GBA slot, to 0AFFFFFFh: empty (bus.lisp's SLOT-READ)
;;;;
;;;; and nothing elsewhere: a read gives 0, a write is lost. Its bus drops
;;;; a halfword's or a word's low address bits, as the ARM9's.
;;;;
;;;; Both CPUs reach memory through src/isa/a32/bus.lisp's ARM-BUS-READ8 ..
;;;; ARM-BUS-WRITE64 (the a32-bus switch), defined again here: the ARM7's map
;;;; while it runs (*ARM7-BUS* 1, arm7cpu.lisp), the ARM9's (bus.lisp) else, as
;;;; the PS2's EE and IOP share src/isa/mips's bus (src/sys/ps2/mem.lisp).

(in-package :sys.nds)

(defun mem7-addr (a)
  "the guest address of the memory the ARM7's bus address A shows (not a register), 0 for none"
  (declare (type u32 a))
  (case (ash a -24)
    (2 (+ +main-base+ (logand a (- +main-size+ 1))))
    (3 (if (logbitp 23 a)
           (+ +arm7-wram-store+ (logand a #xFFFF))
           (case *wramcnt*
             (0 (+ +arm7-wram-store+ (logand a #xFFFF)))
             (1 (+ +wram-base+ (logand a #x3FFF)))
             (2 (+ +wram-base+ #x4000 (logand a #x3FFF)))
             (t (+ +wram-base+ (logand a #x7FFF))))))
    (6 (vram7-addr a))
    (t 0)))

(defun bios7-read (width a)
  "lle: the ARM7's BIOS, which only code in it reads; below BIOSPROT only code below it ([MELONDS]'s ARM7Read8)"
  (declare (type u8 width) (type u32 a))
  (let ((pc (arm-pc *arm7*)))
    (if (or (>= pc #x4000) (and (< a *biosprot*) (>= pc *biosprot*)))
        (case width (8 #xFF) (16 #xFFFF) (t #xFFFFFFFF))
        (mem-rd width (+ +bios7-store+ a)))))

(defun bus7-read (width a)
  "WIDTH (8, 16, 32) bits at A as the ARM7 reads them, A aligned to the width"
  (declare (type u8 width) (type u32 a))
  (cond ((= (ash a -24) 4) (io7-read width a))
        ((build-case (:services nil) (t (< a #x4000))) (bios7-read width a))
        (t (let ((g (mem7-addr a))) (if (= g 0) (slot-read width a 1) (mem-rd width g))))))

(defun bus7-write (width a v)
  "WIDTH bits of V at A as the ARM7 writes them"
  (declare (type u8 width) (type u32 a v))
  (if (= (ash a -24) 4)
      (io7-write width a v)
      (let ((g (mem7-addr a))) (plain-write width g v)))
  nil)

;;; ---- the CPUs' accesses: the ARM7's while it runs, the ARM9's else ---------------------------------------

(defmacro either-read (width a) `(if (= *arm7-bus* 1) (bus7-read ,width ,a) (bus-read ,width ,a)))
(defmacro either-write (width a v) `(if (= *arm7-bus* 1) (bus7-write ,width ,a ,v) (bus-write ,width ,a ,v)))

(defun arm-bus-read8 (a) (declare (type u32 a)) (either-read 8 a))
(defun arm-bus-read16 (a) (declare (type u32 a)) (either-read 16 (logand a #xFFFFFFFE)))
(defun arm-bus-read32 (a) (declare (type u32 a)) (either-read 32 (logand a #xFFFFFFFC)))
(defun arm-bus-read64 (a)
  (declare (type u32 a))
  (let ((w (logand a #xFFFFFFFC)))
    (logior (either-read 32 w) (ash (either-read 32 (wrap 32 (+ w 4))) 32))))
(defun arm-bus-write8 (a v) (declare (type u32 a) (type u8 v)) (either-write 8 a v) nil)
(defun arm-bus-write16 (a v) (declare (type u32 a) (type u16 v)) (either-write 16 (logand a #xFFFFFFFE) v) nil)
(defun arm-bus-write32 (a v) (declare (type u32 a) (type u32 v)) (either-write 32 (logand a #xFFFFFFFC) v) nil)
(defun arm-bus-write64 (a v)
  (declare (type u32 a) (type u64 v))
  (let ((w (logand a #xFFFFFFFC)))
    (either-write 32 w (ldb (byte 32 0) v))
    (either-write 32 (wrap 32 (+ w 4)) (ldb (byte 32 32) v)))
  nil)

;; the running CPU's view, for the HLE BIOSes (bios/: the ARM9's, the ARM7's while it runs)
(defun cpu-read (width a)
  (declare (type u8 width) (type u32 a))
  (case width
    (8 (either-read 8 a))
    (16 (either-read 16 (logand a #xFFFFFFFE)))
    (t (either-read 32 (logand a #xFFFFFFFC)))))
(defun cpu-write (width a v)
  (declare (type u8 width) (type u32 a v))
  (case width
    (8 (either-write 8 a v))
    (16 (either-write 16 (logand a #xFFFFFFFE) v))
    (t (either-write 32 (logand a #xFFFFFFFC) v)))
  nil)
