;;;; state.lisp - CDC Cyber 200 / Model 205 architected state, vector descriptors, and bit-addressed memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 256 x 64-bit register file (R0 hardwired 0), 48-bit bit-addressed P and memory
;;;; (big-endian bit 0 = MSB of 64-bit word), 32-bit scalar and 64-bit memory-to-memory
;;;; vector instructions ([C205HR]).

(in-package :isa.cy200)

(defisa cy200 :width 64 :endian :big :state cy200
  :doc "CDC Cyber 200 / Model 205 64-bit scalar and memory-to-memory vector ISA ([C205HR])")

(defstruct (cy200 (:conc-name cy200-) (:predicate cy200-state-p))
  (r (make-array 256 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (256)))
  (p 0 :type (unsigned-byte 64))
  (np 0 :type (unsigned-byte 64))
  (mon 1 :type (unsigned-byte 8))
  (df 0 :type (unsigned-byte 64))
  (ptb 0 :type (unsigned-byte 64))
  (faddr 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8))
  (exc-code 0 :type (unsigned-byte 16))
  ;; system-mode state (mmu.lisp, sys.lisp): 0 preserves standalone user-mode tests
  (sys-mode 0 :type (unsigned-byte 8))
  (mmu-en 0 :type (unsigned-byte 8))         ; 1 = associative page table translation in Job mode
  (ptl 0 :type (unsigned-byte 32))           ; Space Table / Page Table entry count
  (page-shift 12 :type (unsigned-byte 8))    ; Small page size shift (12 = 4 KiB default)
  (space-lo 0 :type (unsigned-byte 64))      ; Job virtual address lower bound (bytes)
  (space-hi 0 :type (unsigned-byte 64))      ; Job virtual address upper bound (bytes, 0=unbounded)
  (vec-max-len 65535 :type (unsigned-byte 32)) ; Max vector length for bounds checks
  (asid 0 :type (unsigned-byte 16))          ; Current Job Space / Key identifier
  (mon-pkg 0 :type (unsigned-byte 64))       ; Monitor Invisible Exchange Package phys byte addr
  (job-pkg 0 :type (unsigned-byte 64))       ; Job Invisible Exchange Package phys byte addr
  (trap-base 0 :type (unsigned-byte 64))     ; Fallback Trap/Interrupt vector table base bit-addr
  (int-en 0 :type (unsigned-byte 8))         ; Master interrupt enable
  (int-mask 0 :type (unsigned-byte 64))      ; 64-bit Data Flag / channel interrupt mask
  (int-pend 0 :type (unsigned-byte 64))      ; 64-bit pending external / channel / timer IRQs
  (clock 0 :type (unsigned-byte 64))         ; 64-bit Real-Time / Interval Clock
  (timer-cmp 0 :type (unsigned-byte 64))     ; Interval timer compare value
  ;; 16-entry Hardware Associative Page Table (APT / Space Table Registers, [C205HR] ch. 2)
  (apt-va (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16)))
  (apt-pa (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16)))
  (apt-rr 0 :type (unsigned-byte 8))         ; Round-robin APT replacement index (0..15)
  ;; 16 I/O Station Channels ([C205HR] ch. 5)
  (ch-active (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (16)))
  (ch-dir (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (16)))
  (ch-addr (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16)))
  (ch-rem (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (ch-status (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (ch-data (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16)))
  (ch-ready (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (16))))

;; Exception codes
(defconstant +exc-none+       0)
(defconstant +exc-illegal+    1)
(defconstant +exc-halt+       2)
(defconstant +exc-exchange+   3)
(defconstant +exc-page-fault+ 4)
(defconstant +exc-prot-fault+ 5)
(defconstant +exc-div-zero+   6)
(defconstant +exc-vec-bound+  7)
(defconstant +exc-priv+       8)
(defconstant +exc-irq+        9)

;; System constants
(defconstant +cy200-apt-size+ 16)
(defconstant +cy200-max-chans+ 16)
(defconstant +cy200-acc-read+ 0)
(defconstant +cy200-acc-write+ 1)
(defconstant +cy200-acc-exec+ 2)
(defconstant +cy200-ch-idle+ 0)
(defconstant +cy200-ch-in+ 1)
(defconstant +cy200-ch-out+ 2)

;; Vector modifier byte (g) flags
(defconstant +vg-half+      #x01) ; 1 = 32-bit halfword elements, 0 = 64-bit fullword elements
(defconstant +vg-mask+      #x02) ; 1 = control-vector bit-masking enabled
(defconstant +vg-mask-zero+ #x04) ; 1 = store when control bit is 0 (default: store when 1)
(defconstant +vg-bcast-a+   #x08) ; 1 = broadcast scalar R[a] instead of vector A
(defconstant +vg-bcast-b+   #x10) ; 1 = broadcast scalar R[b] instead of vector B

(defexceptions cy200 :place (cy200-exc cpu)
  :kinds ((:illegal +exc-illegal+)
          (:halt +exc-halt+)
          (:exchange +exc-exchange+)
          (:page-fault +exc-page-fault+)
          (:prot-fault +exc-prot-fault+)
          (:div-zero +exc-div-zero+)
          (:vec-bound +exc-vec-bound+)
          (:priv +exc-priv+)
          (:irq +exc-irq+)))

(defregs cy200
  (r :count 256 :width 64 :zero 0 :role :gpr :slot cy200-r))

(defcontrol cy200 :pc (cy200-p cpu) :npc (cy200-np cpu)
  :delay 0 :addr-width 48 :storage 64 :insn-bytes :variable :rel-base :pc)

(defmem cy200 :order :be :addr-width 32)

;;; ---- 64-bit Vector Descriptor helpers -------------------------------------
;;; Descriptor format: bits 63..48 = 16-bit element count (L), bits 47..0 = 48-bit base bit address (B).

(defmacro cy200-desc-len (desc)
  `(bit-field ,desc 48 16))

(defmacro cy200-desc-base (desc)
  `(wrap 48 ,desc))

(defun cy200-make-desc (len base-bit-addr)
  "Construct 64-bit Cyber 205 vector descriptor (LEN in bits 63..48, 48-bit BASE-BIT-ADDR in bits 47..0)."
  (declare (type (unsigned-byte 16) len) (type (unsigned-byte 64) base-bit-addr))
  (logior (ash (wrap 16 len) 48) (wrap 48 base-bit-addr)))

;;; ---- Bit-addressed memory abstraction (flat vs paged virtual memory) ------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *cy200-vmem-bus* nil))

(defmacro cy200-load-b8 (byte-addr)
  (if *cy200-vmem-bus*
      `(cy200-vmem-read8 cpu ,byte-addr)
      `(with-isa (cy200) (mem 8 (wrap 32 ,byte-addr)))))

(defmacro cy200-store-b8 (byte-addr val)
  (if *cy200-vmem-bus*
      `(cy200-vmem-write8 cpu ,byte-addr ,val)
      `(with-isa (cy200) (set-mem 8 (wrap 32 ,byte-addr) ,val))))

(defmacro cy200-load-b32 (byte-addr)
  (if *cy200-vmem-bus*
      `(cy200-vmem-read32 cpu ,byte-addr)
      `(with-isa (cy200) (mem 32 (wrap 32 ,byte-addr)))))

(defmacro cy200-store-b32 (byte-addr val)
  (if *cy200-vmem-bus*
      `(cy200-vmem-write32 cpu ,byte-addr ,val)
      `(with-isa (cy200) (set-mem 32 (wrap 32 ,byte-addr) ,val))))

(defmacro cy200-load-b64 (byte-addr)
  (if *cy200-vmem-bus*
      `(cy200-vmem-read64 cpu ,byte-addr)
      `(with-isa (cy200) (mem 64 (wrap 32 ,byte-addr)))))

(defmacro cy200-store-b64 (byte-addr val)
  (if *cy200-vmem-bus*
      `(cy200-vmem-write64 cpu ,byte-addr ,val)
      `(with-isa (cy200) (set-mem 64 (wrap 32 ,byte-addr) ,val))))
