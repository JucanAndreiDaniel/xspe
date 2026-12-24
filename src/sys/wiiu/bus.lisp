;;;; bus.lisp - Wii U memory map behind Espresso's BATs (XSPE_PPC_BUS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Address regions (big-endian):
;;;;   00000000-01FFFFFF  MEM1 physical mirror (32 MiB eDRAM -> backed at F4000000h)
;;;;   02000000-03EFFFFF  Code / RPX text & data space (31 MiB)
;;;;   03F00000-03F0FFFF  Cafe OS HLE import thunk stubs (64 KiB, within R_PPC_REL24 reach)
;;;;   08000000-082FFFFF  MEM0 foreground SRAM (3 MiB, mirrored at F8000000-F82FFFFF)
;;;;   0C200000-0C27FFFF  Latte GPU / display controller MMIO (also CC200000h)
;;;;   0D000000-0D00FFFF  Hollywood/Latte system MMIO mirror (also CD000000h)
;;;;   0D800000-0D80FFFF  Hollywood/Latte system MMIO (also CD800000h)
;;;;   10000000-4FFFFFFF  MEM2 main application DDR3 (1 GiB virtual window, sparse)
;;;;   E0000000-E0003FFF  Locked L1 cache (16 KiB, also FFC00000-FFC03FFF)
;;;;   F4000000-F5FFFFFF  MEM1 eDRAM (32 MiB, Cafe OS virtual mapping)
;;;;   F8000000-F82FFFFF  MEM0 SRAM mirror (3 MiB -> 08000000h)
;;;;   50000000-53FFFFFF  Staging area used internally by the RPX/ELF loader

(in-package :sys.wiiu)

(defconstant +code-base+ #x02000000)
(defconstant +code-size+ #x01F00000)
(defconstant +mem0-base+ #x08000000)
(defconstant +mem0-size+ #x00300000)
(defconstant +hle-thunk-base+ #x03F00000)
(defconstant +hle-thunk-size+ #x00010000)
(defconstant +mem2-base+ #x10000000)
(defconstant +mem2-size+ #x40000000)
(defconstant +stage-base+ #x50000000)
(defconstant +stage-size+ #x02000000)
(defconstant +lc-base+ #xE0000000)
(defconstant +lc-size+ #x00004000)
(defconstant +mem1-base+ #xF4000000)
(defconstant +mem1-size+ #x02000000)

;; MEM2 spans 10000000h-4FFFFFFFh, MEM1 lies at F4000000h and the locked cache at E0000000h, so
;; the Wii U needs the whole 4 GiB guest memory; loader staging is checked here (inflate scratch
;; in loader.lisp)
(own-memory (+stage-base+ +stage-size+))

(declaim (type u64 *wiiu-unmapped*))
(defparameter *wiiu-unmapped* 0)

(defun bus-reset ()
  (setq *wiiu-unmapped* 0)
  nil)

(defun translate-ea (ea fetch)
  "Translate effective address EA via Espresso's BATs when MSR[IR]/MSR[DR] is set,
   otherwise pass EA straight through."
  (declare (type u32 ea) (type (unsigned-byte 1) fetch))
  (let ((pa (ppc-translate (cur-cpu) ea fetch)))
    (declare (type u64 pa))
    (if (= pa +ppc-no-bat+) ea (wrap 32 pa))))

;; the registers are words. A narrower read takes its lanes of one, a narrower write reads it and writes it back
(defun wiiu-reg-off (a bytes)
  (declare (type u32 a bytes))
  (logand a (if (= bytes 4) #xFFFF #xFFFC)))

(defun wiiu-reg-lanes (w a bytes)
  (declare (type u32 w a bytes))
  (ash w (- (* 8 (- 4 bytes (logand a 3 (- bytes)))))))

(defun wiiu-reg-merge (old a bytes v)
  (declare (type u32 old a bytes v))
  (let ((sh (* 8 (- 4 bytes (logand a 3 (- bytes))))))
    (declare (type u32 sh))
    (wrap 32 (logior (logandc2 old (ash (- (ash 1 (* 8 bytes)) 1) sh)) (ash v sh)))))

(defun wiiu-latte-write (a bytes v)
  (declare (type u32 a bytes v))
  (let ((off (wiiu-reg-off a bytes)))
    (declare (type u32 off))
    (latte-write32 off (if (= bytes 4) v (wiiu-reg-merge (latte-read32 off) a bytes v))))
  nil)

(defun wiiu-hollywood-write (a bytes v)
  (declare (type u32 a bytes v))
  (let ((off (wiiu-reg-off a bytes)))
    (declare (type u32 off))
    (hollywood-write32 off (if (= bytes 4) v (wiiu-reg-merge (hollywood-read32 off) a bytes v))))
  nil)

;; by physical address, after the BATs (below); an access is decided by where it starts. A narrower write to
;; nothing counts its read and its write
(defbusmap wiiu (:sizes (8 16 32) :order :be :aligned t
                 ;; where a physical address's memory lies: the picture and Cafe OS ask
                 :flat (ram-backing-addr #xFFFFFFFF)
                 :default (:read (progn (setq *wiiu-unmapped* (+ *wiiu-unmapped* 1)) 0)
                           :write (setq *wiiu-unmapped* (+ *wiiu-unmapped* (- 2 (ash bytes -2))))))
  (mem1-phys   #x00000000 #x02000000 :ram +mem1-base+)
  (code        #x02000000 #x01F00000 :ram +code-base+)
  (mem0        #x08000000 #x00300000 :ram +mem0-base+)
  (thunks      #x03F00000 #x00010000 :ram +hle-thunk-base+)
  (mem2        #x10000000 #x40000000 :ram +mem2-base+)
  (lc          #xE0000000 #x00004000 :ram +lc-base+)
  (lc-mirror   #xFFC00000 #x00004000 :ram +lc-base+)
  (mem1        #xF4000000 #x02000000 :ram +mem1-base+)
  (mem0-mirror #xF8000000 #x00300000 :ram +mem0-base+)
  ;; the registers show again at every 512 MiB: 0C200000h is CC200000h
  (latte       (:decode #x1FF80000 #x0C200000)
               :read (wiiu-reg-lanes (latte-read32 (wiiu-reg-off a bytes)) a bytes) :write (wiiu-latte-write a bytes v))
  (hollywood   (:decode #x1F7F0000 #x0D000000)
               :read (wiiu-reg-lanes (hollywood-read32 (wiiu-reg-off a bytes)) a bytes)
               :write (wiiu-hollywood-write a bytes v)))

(defun wiiu-peek32 (ea)
  "Non-side-effecting big-endian 32-bit peek for --peek and tests."
  (declare (type u32 ea))
  (let ((ba (ram-backing-addr (translate-ea ea 0))))
    (declare (type u32 ba))
    (if (/= ba #xFFFFFFFF) (mem-read 32 ba) (wiiu-read32 (translate-ea ea 0)))))

;;; ---- XSPE_PPC_BUS hooks (redefine ISA.PPC:PPC-BUS-*) ---------------------------------------

(defun ppc-bus-read8 (ea)
  (declare (type u32 ea))
  (wiiu-read8 (translate-ea ea 0)))

(defun ppc-bus-read16 (ea)
  (declare (type u32 ea))
  (wiiu-read16 (translate-ea ea 0)))

(defun ppc-bus-read32 (ea)
  (declare (type u32 ea))
  (wiiu-read32 (translate-ea ea 0)))

(defun ppc-bus-read64 (ea)
  (declare (type u32 ea))
  (let ((hi (wiiu-read32 (translate-ea ea 0)))
        (lo (wiiu-read32 (translate-ea (wrap 32 (+ ea 4)) 0))))
    (declare (type u32 hi lo))
    (logior (ash hi 32) lo)))

(defun ppc-bus-write8 (ea v)
  (declare (type u32 ea) (type u8 v))
  (wiiu-write8 (translate-ea ea 0) v))

(defun ppc-bus-write16 (ea v)
  (declare (type u32 ea) (type u16 v))
  (wiiu-write16 (translate-ea ea 0) v))

(defun ppc-bus-write32 (ea v)
  (declare (type u32 ea v))
  (wiiu-write32 (translate-ea ea 0) v))

(defun ppc-bus-write64 (ea v)
  (declare (type u32 ea) (type u64 v))
  (wiiu-write32 (translate-ea ea 0) (ldb (byte 32 32) v))
  (wiiu-write32 (translate-ea (wrap 32 (+ ea 4)) 0) (ldb (byte 32 0) v))
  nil)

(defun ppc-bus-fetch32 (ea)
  (declare (type u32 ea))
  (wiiu-read32 (translate-ea ea 1)))
