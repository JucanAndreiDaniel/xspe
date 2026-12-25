;;;; state.lisp - CDC Cyber 180 Virtual State architected state, PVA helpers and flags.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 16 x 64-bit X data registers (X0..X15), 16 x 48-bit A address registers (A0..A15),
;;;; 48-bit Process Virtual Address P (4-bit Ring [47:44] | 12-bit Segment [43:32] |
;;;; 32-bit Byte Offset [31:0]), Monitor/Job state, Processor Mode condition flags,
;;;; trap/exchange state, big-endian byte-addressed memory, 16-bit and 32-bit instructions.

(in-package :isa.cy180)

(defisa cy180 :width 32 :endian :big :state cy180
  :doc "CDC Cyber 180 64-bit Virtual State ISA ([C180VS])")

(defstruct (cy180 (:conc-name cy180-) (:predicate cy180-state-p))
  (x (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16)))
  (a (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16)))
  (p 0 :type (unsigned-byte 64))
  (np 0 :type (unsigned-byte 64))
  (mon 1 :type (unsigned-byte 8))
  (pm 0 :type (unsigned-byte 8))
  (pmask 0 :type (unsigned-byte 32))
  (tcond 0 :type (unsigned-byte 32))
  (asid 0 :type (unsigned-byte 16))
  (tpva 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8))
  (exc-code 0 :type (unsigned-byte 16))
  (state170 0 :type (unsigned-byte 8))
  ;; system-mode state (mmu.lisp, sys.lisp): 0 preserves standalone user-mode tests
  (sys-mode 0 :type (unsigned-byte 8))
  (mmu-en 0 :type (unsigned-byte 8))         ; 1 = segmented/paged PVA translation active
  (stba 0 :type (unsigned-byte 64))          ; Segment Table Base physical address
  (stlen 0 :type (unsigned-byte 32))         ; Segment Table length (descriptors, max 4096)
  (ptba 0 :type (unsigned-byte 64))          ; System Page Table Base physical address
  (ptlen 0 :type (unsigned-byte 32))         ; Page Table length (entries)
  (page-shift 13 :type (unsigned-byte 8))    ; Page size shift (13 = 8 KiB default)
  (key 0 :type (unsigned-byte 16))           ; 16-bit Process Access Key (checked vs segment Lock)
  (mon-xpva 0 :type (unsigned-byte 64))      ; Monitor Process State Exchange Package phys addr
  (job-xpva 0 :type (unsigned-byte 64))      ; Job Process State Exchange Package phys addr
  (trap-base 0 :type (unsigned-byte 64))     ; Trap/Interrupt vector table base phys addr
  (int-en 0 :type (unsigned-byte 8))         ; Master interrupt enable
  (int-mask 0 :type (unsigned-byte 32))      ; 32-bit interrupt enable mask
  (int-pend 0 :type (unsigned-byte 32))      ; 32-bit pending interrupt latch
  (fault-pva 0 :type (unsigned-byte 64))     ; Faulting 48-bit PVA
  ;; 64-entry direct-mapped virtual-address TLB (with lock, segment limit, perms/dirty, and PTE phys addr)
  (tlb-tag (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (64)))
  (tlb-val (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (64)))
  (tlb-lock (make-array 64 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (64)))
  (tlb-lim (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (tlb-perm (make-array 64 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (64)))
  (tlb-pte (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  ;; Real-time / interval timer clock
  (clock 0 :type (unsigned-byte 64))
  (timer-cmp 0 :type (unsigned-byte 64)))

;; Exception codes
(defconstant +exc-none+       0)
(defconstant +exc-illegal+    1)
(defconstant +exc-halt+       2)
(defconstant +exc-trap+       3)
(defconstant +exc-exchange+   4)
(defconstant +exc-prot-fault+ 5)
(defconstant +exc-seg-fault+  6)
(defconstant +exc-div-zero+   7)
(defconstant +exc-overflow+   8)
(defconstant +exc-page-fault+ 9)
(defconstant +exc-priv+       10)
(defconstant +exc-irq+        11)

;; System constants
(defconstant +cy180-tlb-sets+ 64)
(defconstant +cy180-acc-read+ 0)
(defconstant +cy180-acc-write+ 1)
(defconstant +cy180-acc-exec+ 2)
(defconstant +cy180-ring-mon+ 1)
(defconstant +cy180-ring-max+ 15)

;; Processor Mode / Condition Flag bits
(defconstant +pm-z+  #x01) ; Zero / Equal
(defconstant +pm-n+  #x02) ; Negative / Signed Less
(defconstant +pm-c+  #x04) ; Carry / Unsigned Borrow
(defconstant +pm-v+  #x08) ; Signed Overflow
(defconstant +pm-fp+ #x10) ; Floating-point exception accrued

(defexceptions cy180 :place (cy180-exc cpu)
  :kinds ((:illegal +exc-illegal+)
          (:halt +exc-halt+)
          (:trap +exc-trap+)
          (:exchange +exc-exchange+)
          (:prot-fault +exc-prot-fault+)
          (:seg-fault +exc-seg-fault+)
          (:div-zero +exc-div-zero+)
          (:overflow +exc-overflow+)
          (:page-fault +exc-page-fault+)
          (:priv +exc-priv+)
          (:irq +exc-irq+)))

(defregs cy180
  (x :count 16 :width 64 :role :gpr :slot cy180-x)
  (a :count 16 :width 48 :storage 64 :slot cy180-a))

(defcontrol cy180 :pc (cy180-p cpu) :npc (cy180-np cpu)
  :delay 0 :addr-width 48 :storage 64 :insn-bytes :variable :rel-base :pc)

(defmem cy180 :order :be :addr-width 32)

;;; ---- 48-bit Process Virtual Address (PVA) helpers -------------------------

(defmacro cy180-pva-ring (pva)
  "4-bit ring number (bits 47..44) of 48-bit PVA."
  `(bit-field ,pva 44 4))

(defmacro cy180-pva-seg (pva)
  "12-bit segment number (bits 43..32) of 48-bit PVA."
  `(bit-field ,pva 32 12))

(defmacro cy180-pva-off (pva)
  "32-bit byte offset (bits 31..0) of 48-bit PVA."
  `(wrap 32 ,pva))

(defun cy180-make-pva (ring seg off)
  "Construct 48-bit PVA from 4-bit RING, 12-bit SEG, and 32-bit byte offset OFF."
  (declare (type (unsigned-byte 8) ring)
           (type (unsigned-byte 16) seg)
           (type (unsigned-byte 32) off))
  (logior (ash (logand ring 15) 44)
          (ash (logand seg #xFFF) 32)
          (wrap 32 off)))

(defun cy180-pva-add (pva disp)
  "Add signed byte displacement DISP to 48-bit PVA, wrapping the 32-bit offset within its ring and segment."
  (declare (type (unsigned-byte 64) pva)
           (type (signed-byte 64) disp))
  (let ((hi (logand pva #xFFFF00000000))
        (lo (wrap 32 (+ (wrap 32 pva) disp))))
    (declare (type (unsigned-byte 64) hi) (type (unsigned-byte 32) lo))
    (logior hi lo)))

;;; ---- Memory access abstraction (flat vs segmented MMU bus) ----------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *cy180-vmem-bus* nil))

(defmacro cy180-load (n pva)
  (if *cy180-vmem-bus*
      `(,(ecase n
           (8  'cy180-vmem-read8)
           (16 'cy180-vmem-read16)
           (32 'cy180-vmem-read32)
           (64 'cy180-vmem-read64))
        cpu ,pva)
      `(if (/= (cy180-mmu-en cpu) 0)
           (cy180-sys-load cpu ,n ,pva)
           (with-isa (cy180) (mem ,n (wrap 32 ,pva))))))

(defmacro cy180-store (n pva val)
  (if *cy180-vmem-bus*
      `(,(ecase n
           (8  'cy180-vmem-write8)
           (16 'cy180-vmem-write16)
           (32 'cy180-vmem-write32)
           (64 'cy180-vmem-write64))
        cpu ,pva ,val)
      `(if (/= (cy180-mmu-en cpu) 0)
           (cy180-sys-store cpu ,n ,pva ,val)
           (with-isa (cy180) (set-mem ,n (wrap 32 ,pva) ,val)))))

;;; ---- Condition Flag & Branch Condition helpers ----------------------------

(defun cy180-set-zn (cpu res)
  "Update PM Z and N from 64-bit RES, clearing C and V while preserving FP flag."
  (declare (type cy180 cpu) (type (unsigned-byte 64) res))
  (let ((r (wrap 64 res))
        (keep (logand (cy180-pm cpu) #xF0)))
    (setf (cy180-pm cpu)
          (logior keep
                  (b2i (= r 0))
                  (ash (bit-at r 63) 1))))
  nil)

(defun cy180-set-zncv (cpu res cy ov)
  "Update PM Z, N, C, V from 64-bit RES, carry CY, and signed overflow OV."
  (declare (type cy180 cpu) (type (unsigned-byte 64) res)
           (type (unsigned-byte 8) cy ov))
  (let ((r (wrap 64 res))
        (keep (logand (cy180-pm cpu) #xF0)))
    (setf (cy180-pm cpu)
          (logior keep
                  (b2i (= r 0))
                  (ash (bit-at r 63) 1)
                  (ash (logand cy 1) 2)
                  (ash (logand ov 1) 3))))
  nil)

(defun cy180-eval-cond (cpu cc)
  "Evaluate 4-bit PM condition code CC (0=always, 1=Z, 2=NZ, 3=LT, 4=GE, 5=LE, 6=GT, 7=ULT, 8=UGE) -> 0 or 1."
  (declare (type cy180 cpu) (type (unsigned-byte 8) cc))
  (let* ((pm (cy180-pm cpu))
         (z (bit-at pm 0))
         (n (bit-at pm 1))
         (c (bit-at pm 2))
         (v (bit-at pm 3))
         (lt (logxor n v)))
    (case (logand cc 15)
      (0 1)                         ; always
      (1 z)                         ; EQ / Z
      (2 (logxor 1 z))              ; NE / NZ
      (3 lt)                        ; LT (signed)
      (4 (logxor 1 lt))             ; GE (signed)
      (5 (logior z lt))             ; LE (signed)
      (6 (logand (logxor 1 z) (logxor 1 lt))) ; GT (signed)
      (7 c)                         ; ULT / C
      (8 (logxor 1 c))              ; UGE / NC
      (t 0))))

(defun cy180-fp-accrue (cpu flags)
  "Accrue IEEE float exception flags into PM.FP and TCOND."
  (declare (type cy180 cpu) (type (unsigned-byte 8) flags))
  (when (/= flags 0)
    (setf (cy180-pm cpu) (logior (cy180-pm cpu) +pm-fp+)
          (cy180-tcond cpu) (logior (cy180-tcond cpu) flags)))
  nil)
