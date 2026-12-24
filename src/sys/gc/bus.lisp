;;;; bus.lisp - the GameCube's memory map: the 750's BATs in front, MEM1, the locked cache, the devices' registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The Gekko's loads, stores and fetches come here (src/isa/ppc/bus.lisp,
;;;; the ppc-bus switch) with an effective address, which the 750's BATs
;;;; translate (src/isa/ppc/oea.lisp PPC-TRANSLATE: data through the
;;;; DBATs, fetches through the IBATs, the address as it is in real mode).
;;;; An address no BAT maps is not described (the page table walk is not):
;;;; it is said and the run stops; the access reads 0. The physical map
;;;; ([DOLPHIN] Source/Core/Core/HW/Memmap.cpp, MMIO registration of each
;;;; device):
;;;;
;;;;   00000000-017FFFFF  MEM1, 24 MiB, big-endian (guest memory at the
;;;;                      same address)
;;;;   0C000000  CP, 0C001000 PE, 0C002000 VI, 0C004000 MI, 0C005000 DSP:
;;;;             16-bit registers (a 32-bit access is two, the high one first)
;;;;   0C003000  PI, 0C006000 DI, 0C006400 SI, 0C006800 EXI, 0C006C00 AI:
;;;;             32-bit registers (a narrower read takes its part of the
;;;;             word; a narrower write is not described but the SI's buffer's)
;;;;   0C008000  the graphics FIFO's write-gather pipe (writes, gx.lisp)
;;;;   08000000-0BFFFFFF  the EFB as the CPU reads and writes it (words, gx.lisp)
;;;;   E0000000-E0003FFF  the locked cache's 16 KiB (guest memory at +LC-MEM+: all
;;;;             the machine's memory lies below 512 MiB, a window a 32-bit host
;;;;             can give; HID2[LCE] is not checked)
;;;;
;;;; Any other physical address is not described: counted, said the first
;;;; time (64 places at most), a read gives 0. The MI's registers
;;;; (0C004000h) are kept as written, with MI_IMR (1Ch) and MI_ICR (1Eh,
;;;; W1C) routed to PI +INT-MI+ (bit 7); protection faults are not
;;;; enforced yet (a gap).
;;;;
;;;; Every access to MEM1 here, the CPU's loads, stores and fetches and the
;;;; DMAs', first checks the 4 KiB pages it lands on for copies GX keeps on
;;;; the GPU (ISA.GX:GX-TOUCH, src/isa/gx/state.lisp): one there that the
;;;; access overlaps is written back before it, as the console's copy would
;;;; have been in memory all along.

(in-package :sys.gc)

(defconstant +mem1-size+ #x01800000)
(defconstant +mem2-base+ #x10000000)
(defconstant +mem2-size+ #x04000000)
(defconstant +lc-base+ #xE0000000)
(defconstant +lc-size+ #x4000)
(defconstant +lc-mem+ #x03000000)       ; behind ARAM (dsp.lisp)
(own-memory (+lc-mem+ +lc-size+))

(declaim (type (simple-array (unsigned-byte 16) (64)) *mi-regs*) (type u64 *gc-unmapped*) (type u8 *bat-said*))
(defparameter *mi-regs* (make-array 64 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *gc-unmapped* 0)         ; accesses no device answered
(defparameter *bat-said* 0)

;; the memory interface (no offset wraps: the ones past its registers are counted). Only the interrupts' mask and causes
;; do something, and a store at the odd address in either of them is kept and tells nobody
(defdevice mi :size #x100000000 :width 16
  :rest (progn (io-unknown +dev-mi+ off 16 0 0) 0)
  :rest-write ((io-unknown +dev-mi+ off 16 1 v)))
(defdevreg mi kept (#x00 :count 14 :stride 2) :place (aref *mi-regs* i) :reset 0)
(defdevreg mi imr #x1C :place (aref *mi-regs* #x0E) :reset 0 :write ((when (evenp off) (mi-update-irq))))
(defdevreg mi icr #x1E :place (aref *mi-regs* #x0F) :reset 0 :fields ((causes 0 16 :w1c))
  :write ((if (evenp off) (mi-update-irq) (setf (aref *mi-regs* #x0F) v))))
(defdevreg mi more (#x20 :count 48 :stride 2) :place (aref *mi-regs* (+ i #x10)) :reset 0)
(define-device-access mi :read mi-read16 :write mi-write16)

(defun mi-update-irq ()
  "drive PI +INT-MI+ (bit 7) from MI_IMR (1Ch) & MI_ICR (1Eh)"
  (pi-set +int-mi+ (if (/= (logand (devreg mi imr) (devreg mi icr)) 0) 1 0))
  nil)

(defun mi-raise-irq (bits)
  "latch BITS into MI_ICR (1Eh) and update PI +INT-MI+"
  (declare (type u16 bits))
  (setf (devreg mi icr) (logior (devreg mi icr) bits))
  (mi-update-irq)
  nil)

(defun bus-reset ()
  (mi-registers-reset)
  (mi-update-irq)
  (setq *gc-unmapped* 0 *bat-said* 0)
  nil)

(defun unmapped (pa width write value)
  (declare (type u32 pa value) (type u8 width write))
  (setq *gc-unmapped* (+ *gc-unmapped* 1))
  (io-unknown +dev-bus+ pa width write value)
  nil)

;; Hollywood register hooks (0D000000h / 0D800000h): src/sys/wii/hollywood.lisp defines them again
(declaim (notinline hw-reset hw-read32 hw-write32 hw-update-irqs hw-di-irq))
(defun hw-reset () nil)
(defun hw-update-irqs () nil)
(defun hw-di-irq (on) (declare (type u8 on) (ignore on)) nil)
(defun hw-read32 (off) (declare (type u32 off)) (unmapped (logior #x0D000000 off) 32 0 0) 0)
(defun hw-write32 (off v) (declare (type u32 off v)) (unmapped (logior #x0D000000 off) 32 1 v) nil)

(defmacro mem1-p (pa n) `(<= (+ ,pa ,(floor n 8)) +mem1-size+))
(defmacro mem2-p (pa n)
  `(and (= +gc-wii+ 1) (>= ,pa +mem2-base+) (<= (+ ,pa ,(floor n 8)) (+ +mem2-base+ +mem2-size+))))
;;; ---- code for the recompiler's blocks (src/rec/ppcx86.lisp, loop.lisp) ------------------------------------
;;; A block holds the Gekko's code where its fetch is translated as the IPL leaves the BATs, MEM1 at 80000000h
;;; (cached) and C0000000h (uncached): an effective address whose physical one is its low 30 bits, in MEM1
;;; (CODE-BLOCK-P), so a block keyed by its effective address holds the same code whatever BATs map it so; code in
;;; real mode or mapped otherwise is interpreted. A block ends at a 128 KiB boundary, a BAT's smallest block. The
;;; recompiler marks the 256-byte lines of MEM1 it read code from (*CODE-LINES*); a store to one (the CPU, a DSP or
;;; EXI DMA, all through MEM1-WRITE) unmarks it and queues it (*CODE-DIRTY*), and the recompiler drops the blocks
;;; at both its effective addresses before it runs another (CODE-DIRTY-NEXT), every block when more lines were
;;; stored to than the queue holds, as the N64's RDRAM does (src/sys/n64/rdram.lisp). GX's copies into MEM1, which
;;; a GPU host may keep in its own images, say the memory they cover when they run (ISA.GX:GX-COPIED, below). A
;;; build whose CPU runs in its interpreter only (the interp switch) marks and drops nothing.

(defconstant +code-lines+ (ash +mem1-size+ -8))
(defconstant +code-queue+ 64)
(defconstant +code-none+ #xFFFFFFFF)     ; CODE-DIRTY-NEXT: no line of code was stored to
(defconstant +code-all+ #xFFFFFFFE)      ; more were than the queue holds: every block dropped
;;; BY HAND (#1294): the lines of code the recompiler read. Wanted: DEFINE-CODE-WATCH that also stops the running block.
(defmacro define-code-lines ()
  `(progn
     (declaim (type (simple-array u8 (,+code-lines+)) *code-lines*)
              (type (simple-array u32 (,+code-queue+)) *code-dirty*))
     (defparameter *code-lines* (make-array ,+code-lines+ :element-type 'u8 :initial-element 0)
       "1 for each 256-byte line of MEM1 a block holds code of")
     (defparameter *code-dirty* (make-array ,+code-queue+ :element-type 'u32 :initial-element 0)
       "the marked lines stored to since the recompiler last looked")))
(define-code-lines)
(declaim (type u8 *code-ndirty* *code-taken* *code-overflow* *code-stored*))
(defparameter *code-ndirty* 0)
(defparameter *code-taken* 0 "the queued lines CODE-DIRTY-NEXT gave since the last store to a marked one")
(defparameter *code-overflow* 0 "1: more lines were stored to than *CODE-DIRTY* holds")
(defparameter *code-stored* 0 "1 once a store reached a line of code, until the recompiler drops its blocks")

(defun code-block-p (ea)
  "may a block hold the Gekko's instruction at EA? Its fetch translated to EA's low 30 bits, in MEM1 (above)"
  (declare (type u32 ea))
  (let ((pa (logand ea #x3FFFFFFF)))
    (and (>= ea #x80000000) (< pa +mem1-size+) (= (ppc-translate *cpu* ea 1) pa))))

(defun code-read (ea)
  "the instruction word at EA, a block's (CODE-BLOCK-P), as the fetch reads it from MEM1; its line marked"
  (declare (type u32 ea))
  (let ((pa (logand ea #x3FFFFFFF)))
    (declare (type u32 pa))
    (when (< pa +mem1-size+)
      (setf (aref *code-lines* (ash pa -8)) 1)
      (isa.gx:gx-touch *gx* pa 4))
    (mem-read 32 pa)))

(defun code-stored (pa)
  "a store at PA in MEM1: a line a block holds code of unmarked and queued"
  (declare (type u32 pa))
  (let ((ln (ash pa -8)))
    (when (and (< ln +code-lines+) (/= (aref *code-lines* ln) 0))
      (setf (aref *code-lines* ln) 0)
      (if (< *code-ndirty* +code-queue+)
          (setf (aref *code-dirty* *code-ndirty*) ln *code-ndirty* (+ *code-ndirty* 1))
          (setq *code-overflow* 1))
      (setq *code-stored* 1)))
  nil)

(defun isa.gx:gx-copied (g pa bytes)
  "GX copied BYTES from PA (src/isa/gx/copy.lisp): the lines of code there stored to (CODE-STORED)"
  (declare (type isa.gx:flipper g) (type u32 pa bytes) (ignorable g pa bytes))
  (build-case
    (:interp nil)
    (t (unless (= bytes 0)
         (loop for ln of-type u32 from (ash pa -8) to (ash (+ pa bytes -1) -8)
               while (< ln +code-lines+)
               do (code-stored (ash ln 8))))))
  nil)

(defun code-dirty-next ()
  "the physical address of the next line of code a store reached since the last call, +CODE-NONE+ when none,
   +CODE-ALL+ when every block is to be dropped"
  (cond ((= *code-overflow* 1)
         (setq *code-overflow* 0 *code-ndirty* 0 *code-taken* 0)
         +code-all+)
        ((< *code-taken* *code-ndirty*)
         (let ((ln (aref *code-dirty* *code-taken*)))
           (setq *code-taken* (+ *code-taken* 1))
           (ash ln 8)))
        (t (setq *code-ndirty* 0 *code-taken* 0) +code-none+)))

;; a store to a line of code is queued for the recompiler (above)
(defmacro code-store (pa) `(build-case (:interp nil) (t (code-stored ,pa))))

;;; physical accesses (the DMAs' too). GX's copies of MEM1 and MEM2 kept on the GPU are written back before an access to
;;; them. A memory answers an access that lies in it whole; no other one is cut at a line's end
(defbusmap gc (:order :be :sizes (8 16 32 64) :aligned t :flat (gc-flat #xFFFFFFFF)
               :default (:read (progn (unmapped a (* 8 bytes) 0 0) 0) :write (unmapped a (* 8 bytes) 1 v)))
  (mem1 #x00000000 #x01800000 :ram 0 :limit +mem1-size+ :share 900000
        :before (isa.gx:gx-touch *gx* a bytes) :after-write (code-store a))
  (mem2 #x10000000 #x04000000 :when (= +gc-wii+ 1) :ram +mem2-base+ :limit +mem2-size+ :share 50000
        :before (isa.gx:gx-touch *gx* a bytes))
  (lc   #xE0000000 #x00004000 :ram +lc-mem+ :limit +lc-size+)
  (efb  #x08000000 #x04000000 :sizes (32) :read (efb-read32 a) :write (efb-write32 a v))
  (cp   #x0C000000 #x1000 :width 16 :part t :read (cp-read16 off) :write (cp-write16 off v))
  (pe   #x0C001000 #x1000 :width 16 :part t :read (pe-read16 off) :write (pe-write16 off v))
  (vi   #x0C002000 #x1000 :width 16 :part t :read (vi-read16 off) :write (vi-write16 off v))
  (pint #x0C003000 #x1000
        :width 32 :part t :read (pi-read32 (logand off #xFFC)) :write (pi-write32 (logand off #xFFC) v))
  (mi   #x0C004000 #x1000 :width 16 :part t :read (mi-read16 off) :write (mi-write16 off v))
  (dsp  #x0C005000 #x1000 :width 16 :part t :read (dsp-read16 off) :write (dsp-write16 off v))
  (pipe #x0C008000 #x1000 :write (gx-fifo-write bytes v)) ; an access of any size is so many bytes
  ;; the Wii has these four at 0D006000h too
  (di   #x0C006000 #x400 :count 2 :stride #x1000000 :when (<= i +gc-wii+)
        :width 32 :part t :read (di-read32 (logand off #x3FC)) :write (di-write32 (logand off #x3FC) v))
  (si   #x0C006400 #x400 :count 2 :stride #x1000000 :when (<= i +gc-wii+)
        :width 32 :part t :read (si-read32 (logand off #x3FC)) :write (si-write32 (logand off #x3FC) v))
  (exi  #x0C006800 #x400 :count 2 :stride #x1000000 :when (<= i +gc-wii+)
        :width 32 :part t :read (exi-read32 (logand off #x3FC)) :write (exi-write32 (logand off #x3FC) v))
  (ai   #x0C006C00 #x400 :count 2 :stride #x1000000 :when (<= i +gc-wii+)
        :width 32 :part t :read (ai-read32 (logand off #x3FC)) :write (ai-write32 (logand off #x3FC) v))
  ;; Hollywood's nine pages, and again for the processor in it
  (hw   #x0D000000 #x1000 :count 9 :stride #x10000 :when (= +gc-wii+ 1)
        :width 32 :part t :read (hw-read32 (logand a #xFFFFC)) :write (hw-write32 (logand a #xFFFFC) v))
  (hw-2 #x0D800000 #x1000 :count 9 :stride #x10000 :when (= +gc-wii+ 1)
        :width 32 :part t :read (hw-read32 (logand a #xFFFFC)) :write (hw-write32 (logand a #xFFFFC) v))
  ;; 64 bits elsewhere are two words, each decoded again
  (wide #x00000000 #x100000000 :sizes (64) :width 32 :read 0 :write :ignored))

;; a physical read that says its result's type at the call. The Wii's drivers (src/sys/wii) use these: a write to its
;; IPC runs a driver inside the bus, whose reads are lowered before the bus's own type is known
(defmacro pa-read8 (pa) `(the u8 (gc-read8 ,pa)))
(defmacro pa-read16 (pa) `(the u16 (gc-read16 ,pa)))
(defmacro pa-read32 (pa) `(the u32 (gc-read32 ,pa)))

;;; the CPU's accesses: translated first

(defconstant +no-pa+ #xFFFFFFFF)       ; a miss: reads 0, writes go nowhere

(defun bat-miss (ea fetch)
  "EA maps through no BAT: said once, the run stops"
  (declare (type u32 ea) (type u8 fetch))
  (when (= *bat-said* 0)
    (setq *bat-said* 1)
    (if (= fetch 1)
        (say 0 "gc: the fetch at " (hex ea 8) " maps through no IBAT (MSR " (hex (ppu-msr *cpu*) 8)
             "): the page table walk is not described, the run stops")
        (say 0 "gc: the access at " (hex ea 8) " maps through no DBAT (MSR " (hex (ppu-msr *cpu*) 8) ", pc "
             (hex (wrap 32 (ppu-pc *cpu*)) 8) "): the page table walk is not described, the run stops")))
  (setq *gc-stop* 3)
  +no-pa+)

(defun data-pa (ea)
  (declare (type u32 ea))
  (let ((pa (ppc-translate *cpu* ea 0)))
    (declare (type u64 pa))
    (if (= pa +ppc-no-bat+) (bat-miss ea 0) pa)))

;;; BY HAND (#1259): an effective address goes through the BATs before the map. Wanted: a :for of DEFBUSMAP whose
;;; address is translated first, with what a miss gives.
(defun ppc-bus-read8 (a) (declare (type u32 a)) (let ((pa (data-pa a))) (if (= pa +no-pa+) 0 (gc-read8 pa))))
(defun ppc-bus-read16 (a) (declare (type u32 a)) (let ((pa (data-pa a))) (if (= pa +no-pa+) 0 (gc-read16 pa))))
(defun ppc-bus-read32 (a) (declare (type u32 a)) (let ((pa (data-pa a))) (if (= pa +no-pa+) 0 (gc-read32 pa))))
(defun ppc-bus-read64 (a) (declare (type u32 a)) (let ((pa (data-pa a))) (if (= pa +no-pa+) 0 (gc-read64 pa))))
(defun ppc-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (let ((pa (data-pa a))) (unless (= pa +no-pa+) (gc-write8 pa v))) nil)
(defun ppc-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (let ((pa (data-pa a))) (unless (= pa +no-pa+) (gc-write16 pa v))) nil)
(defun ppc-bus-write32 (a v)
  (declare (type u32 a) (type u32 v))
  (let ((pa (data-pa a))) (unless (= pa +no-pa+) (gc-write32 pa v))) nil)
(defun ppc-bus-write64 (a v)
  (declare (type u32 a) (type u64 v))
  (let ((pa (data-pa a))) (unless (= pa +no-pa+) (gc-write64 pa v))) nil)

;; a machine's own memory that code is fetched from, beside the ones below: the word at PA, or 100000000h for none
(declaim (notinline gc-fetch-other))
(defun gc-fetch-other (pa)
  (declare (type u32 pa) (ignore pa))
  (the u64 #x100000000))

;; a fetch: through the IBATs, from MEM1, MEM2 (on Wii), the locked cache or what GC-FETCH-OTHER has
(defun ppc-bus-fetch32 (a)
  (declare (type u32 a))
  (let ((pa (ppc-translate *cpu* a 1)))
    (declare (type u64 pa))
    (cond ((= pa +ppc-no-bat+) (bat-miss a 1) 0)
          ((/= (gc-flat (wrap 32 pa)) #xFFFFFFFF) (gc-read32 (wrap 32 pa)))
          ((< (gc-fetch-other (wrap 32 pa)) #x100000000) (wrap 32 (gc-fetch-other (wrap 32 pa))))
          (t (when (= (logand *bat-said* 2) 0)
               (setq *bat-said* (logior *bat-said* 2))
               (say 0 "gc: a fetch at " (hex a 8) " reads physical " (hex pa 8)
                    ", which holds no code (not MEM1): the run stops"))
             (setq *gc-stop* 3)
             0))))
