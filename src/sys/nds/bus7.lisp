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
;;;;   04000000h  its registers (io7.lisp); 04800000h the Wi-Fi's (wifi.lisp)
;;;;   06000000h  VRAM's banks C and D while VRAMCNT gives them to it
;;;;              (vram.lisp's VRAM7-BANK), mirrored to 06FFFFFFh
;;;;   08000000h  the GBA slot, to 0AFFFFFFh (gbaslot.lisp)
;;;;
;;;; and nothing elsewhere: a read gives 0, a write is lost. Its bus drops
;;;; a halfword's or a word's low address bits, as the ARM9's.
;;;;
;;;; Both CPUs reach memory through src/isa/a32/bus.lisp's ARM-BUS-READ8 ..
;;;; ARM-BUS-WRITE64 (the a32-bus switch), defined again here: the ARM7's map
;;;; while it runs (*ARM7-BUS* 1, arm7cpu.lisp), the ARM9's (bus.lisp) else, as
;;;; the PS2's EE and IOP share src/isa/mips's bus (src/sys/ps2/mem.lisp).

(in-package :sys.nds)

(defmacro arm7-pc () '(arm-pc *arm7*))

;; the memory that the ARM7 reaches, which the sound capture writes too (spu.lisp)
(defbusmap arm7-memory (:bits 32 :order :le :sizes (8 16 32) :aligned t :open 0)
  (main        #x02000000 #x1000000 :mirror #x400000 :ram +main-base+ :before-write (code-store (main-line off)))
  (own-wram    #x03800000 #x800000 :mirror #x10000 :ram +arm7-wram-store+)
  (wram-none   #x03000000 #x800000 :when (= *wramcnt* 0) :mirror #x10000 :ram +arm7-wram-store+)
  (wram-first  #x03000000 #x800000 :when (= *wramcnt* 1) :mirror #x4000 :ram +wram-base+)
  (wram-second #x03000000 #x800000 :when (= *wramcnt* 2) :mirror #x4000 :ram (+ +wram-base+ #x4000))
  (wram        #x03000000 #x800000 :mirror #x8000 :ram +wram-base+)
  ;; VRAM's banks C and D in two slots of 128 KiB, mirrored (GBATEK "DS Memory Control - VRAM" *(unverified)*, [MELONDS]
  ;; src/GPU.h's ReadVRAM_ARM7); with both at one slot D is the one seen, the later one, as in the other spaces
  (vram-d-low  (:decode #xFF020000 #x06000000) :when (vram7-bank 3 0) :mirror #x20000 :ram (vram-bank-at 3)
               :before-write (vram7-changed 3 off))
  (vram-d-high (:decode #xFF020000 #x06020000) :when (vram7-bank 3 1) :mirror #x20000 :ram (vram-bank-at 3)
               :before-write (vram7-changed 3 off))
  (vram-c-low  (:decode #xFF020000 #x06000000) :when (vram7-bank 2 0) :mirror #x20000 :ram (vram-bank-at 2)
               :before-write (vram7-changed 2 off))
  (vram-c-high (:decode #xFF020000 #x06020000) :when (vram7-bank 2 1) :mirror #x20000 :ram (vram-bank-at 2)
               :before-write (vram7-changed 2 off)))

(defmacro lle-bios () "a build that reads the user's BIOS image" '(build-case (:services nil) (t t)))

(defbusmap arm7-bus (:bits 32 :order :le :sizes (8 16 32) :aligned t
                     :default (:read (arm7-mem-read (* 8 bytes) a) :write (arm7-mem-write (* 8 bytes) a v)))
  ;; lle: its BIOS, which only code in it reads; below BIOSPROT only code below it ([MELONDS]'s ARM7Read8)
  (bios-shut      0 #x4000 :when (and (lle-bios) (>= (arm7-pc) #x4000)) :width 8 :read #xFF)
  (bios-protected 0 #x4000 :when (and (lle-bios) (>= (arm7-pc) *biosprot*)) :window (0 *biosprot*) :width 8 :read #xFF)
  (bios           0 #x4000 :when (lle-bios) :rom +bios7-store+)
  (registers      #x04000000 #x1000000 :read (io7-read (* 8 bytes) a) :write (io7-write (* 8 bytes) a v))
  ;; the GBA slot, as the ARM9's (bus.lisp)
  (gba-rom        #x08000000 #x2000000 :when (slot-of 1) :width 16 :part :read :read (gba-rom-half off (slot-decay *exmemcnt7*)))
  (gba-rom-lost   #x08000000 #x2000000 :when (slot-of 1) :sizes (16 32) :write (gba-card-write a (ldb (byte 8 0) v)))
  (gba-save       #x0A000000 #x1000000 :when (slot-of 1) :width 8 :read (gba-save-read a) :write (gba-card-write a v)))

(defun arm7-mem-read (width a)
  (declare (type u8 width) (type u32 a))
  (case width (8 (arm7-memory-read8 a)) (16 (arm7-memory-read16 a)) (t (arm7-memory-read32 a))))
(defun arm7-mem-write (width a v)
  (declare (type u8 width) (type u32 a v))
  (case width
    (8 (arm7-memory-write8 a (logand v #xFF)))
    (16 (arm7-memory-write16 a (logand v #xFFFF)))
    (t (arm7-memory-write32 a v)))
  nil)

(defun bus7-read (width a)
  "WIDTH (8, 16, 32) bits at A as the ARM7 reads them, A aligned to the width"
  (declare (type u8 width) (type u32 a))
  (case width (8 (arm7-bus-read8 a)) (16 (arm7-bus-read16 a)) (t (arm7-bus-read32 a))))

(defun bus7-write (width a v)
  "WIDTH bits of V at A as the ARM7 writes them"
  (declare (type u8 width) (type u32 a v))
  (case width
    (8 (arm7-bus-write8 a (logand v #xFF)))
    (16 (arm7-bus-write16 a (logand v #xFFFF)))
    (t (arm7-bus-write32 a v)))
  nil)

;;; ---- the CPUs' accesses: the ARM7's while it runs, the ARM9's else ---------------------------------------

(defbusmap running-cpu (:bits 32 :order :le :sizes (8 16 32) :aligned :own :for ((isa.a32::arm-bus))
                        :default (:read (bus-read (* 8 bytes) a) :write (bus-write (* 8 bytes) a v)))
  (arm7 0 #x100000000 :when (= *arm7-bus* 1) :read (bus7-read (* 8 bytes) a) :write (bus7-write (* 8 bytes) a v)))

;; two words, the lower address first
(defun arm-bus-read64 (a)
  (declare (type u32 a))
  (let ((w (logand a #xFFFFFFFC)))
    (logior (arm-bus-read32 w) (ash (arm-bus-read32 (wrap 32 (+ w 4))) 32))))
(defun arm-bus-write64 (a v)
  (declare (type u32 a) (type u64 v))
  (let ((w (logand a #xFFFFFFFC)))
    (arm-bus-write32 w (ldb (byte 32 0) v))
    (arm-bus-write32 (wrap 32 (+ w 4)) (ldb (byte 32 32) v)))
  nil)

;; the running CPU's view, for the HLE BIOSes (bios/: the ARM9's, the ARM7's while it runs)
(defun cpu-read (width a)
  (declare (type u8 width) (type u32 a))
  (case width (8 (running-cpu-read8 a)) (16 (running-cpu-read16 a)) (t (running-cpu-read32 a))))
(defun cpu-write (width a v)
  (declare (type u8 width) (type u32 a v))
  (case width
    (8 (running-cpu-write8 a (logand v #xFF)))
    (16 (running-cpu-write16 a (logand v #xFFFF)))
    (t (running-cpu-write32 a v)))
  nil)
