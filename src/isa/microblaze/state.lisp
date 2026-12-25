;;;; state.lisp - MicroBlaze architected state, MSR/SPRs, MMU/TLB state, IMM prefix and helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MBREF] chapters 2-5: 32 32-bit GPRs (r0 hardwired 0), Machine Status
;;;; Register MSR (BE[0], IE[1], C[2], BIP[3], FSL[4], ICE[5], DZ[6], DCE[7],
;;;; EE[8], EIP[9], PVR[10], UM[11], UMS[12], VM[13], VMS[14], CC[31]=C),
;;;; EAR/ESR/FSR/BTR/EDR/SLR/SHR/PID/ZPR/TLBX/TLBLO/TLBHI/TLBSX/PVR SPRs,
;;;; 64-entry UTLB, 16-bit IMM prefix latch, LL/SC reservation (lwx/swx),
;;;; 16 FSL stream channels (get/put), and optional delay-slot branches.

(in-package :isa.microblaze)

(defisa microblaze :width 32 :endian :big :state microblaze
  :doc "Xilinx/AMD MicroBlaze 32-bit RISC soft processor")

(defstruct (microblaze (:conc-name mb-))
  (r (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (msr 0 :type (unsigned-byte 32))          ; Machine Status Register (C at bit 2 and bit 31)
  (ear 0 :type (unsigned-byte 32))          ; Exception Address Register (SPR #x0003)
  (esr 0 :type (unsigned-byte 32))          ; Exception Status Register (SPR #x0005)
  (fsr 0 :type (unsigned-byte 32))          ; Floating-Point Status Register (SPR #x0007)
  (btr 0 :type (unsigned-byte 32))          ; Branch Target Register (SPR #x000B)
  (edr 0 :type (unsigned-byte 32))          ; Exception Data Register (SPR #x000D)
  (slr 0 :type (unsigned-byte 32))          ; Stack Low Register (SPR #x0800)
  (shr 0 :type (unsigned-byte 32))          ; Stack High Register (SPR #x0802)
  (pid 0 :type (unsigned-byte 32))          ; MMU Process ID Register (SPR #x1000, bits [7:0])
  (zpr 0 :type (unsigned-byte 32))          ; MMU Zone Protection Register (SPR #x1001)
  (tlbx 0 :type (unsigned-byte 32))         ; MMU TLB Index Register (SPR #x1002)
  (tlblo 0 :type (unsigned-byte 32))        ; MMU TLB Low Register (SPR #x1003)
  (tlbhi 0 :type (unsigned-byte 32))        ; MMU TLB High Register (SPR #x1004)
  (utlb-hi (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (utlb-lo (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (utlb-tid (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (64)))
  (pvr (make-array 13 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (13)))
  (vec-base 0 :type (unsigned-byte 32))     ; C_BASE_VECTORS (default #x00000000)
  (irq-pending 0 :type (unsigned-byte 8))   ; external interrupt pending
  (brk-pending 0 :type (unsigned-byte 8))   ; external hardware break pending
  (in-delay 0 :type (unsigned-byte 8))      ; 1 while executing a branch delay slot
  (btr-next 0 :type (unsigned-byte 32))     ; active branch target while in delay slot
  (imm-valid 0 :type (unsigned-byte 8))     ; 1 when previous instruction was IMM
  (imm-val 0 :type (unsigned-byte 32))      ; upper 16 bits latched by IMM (imm << 16)
  (imm-set 0 :type (unsigned-byte 8))       ; 1 if current instruction was IMM (keep latch)
  (lr-valid 0 :type (unsigned-byte 8))      ; atomic reservation valid (lwx/swx)
  (lr-addr 0 :type (unsigned-byte 32))      ; atomic reserved word address
  (fsl (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (spr (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (nnpc 0 :type (unsigned-byte 32))
  (jmp 0 :type (unsigned-byte 8))
  (exc 0 :type (unsigned-byte 8)))

;;; ---- SPR indices ([MBREF] Table 2-3 / MFS / MTS) --------------------------

(defconstant +spr-pc+    #x0000)
(defconstant +spr-msr+   #x0001)
(defconstant +spr-ear+   #x0003)
(defconstant +spr-esr+   #x0005)
(defconstant +spr-fsr+   #x0007)
(defconstant +spr-btr+   #x000B)
(defconstant +spr-edr+   #x000D)
(defconstant +spr-slr+   #x0800)
(defconstant +spr-shr+   #x0802)
(defconstant +spr-pid+   #x1000)
(defconstant +spr-zpr+   #x1001)
(defconstant +spr-tlbx+  #x1002)
(defconstant +spr-tlblo+ #x1003)
(defconstant +spr-tlbhi+ #x1004)
(defconstant +spr-tlbsx+ #x1005)
(defconstant +spr-pvr0+  #x2000)

;;; ---- Architectural ESR.EC codes ([MBREF] Table 2-8) -----------------------

(defconstant +esr-ec-fsl+        #x00)
(defconstant +esr-ec-unaligned+  #x01)
(defconstant +esr-ec-illegal+    #x02)
(defconstant +esr-ec-ibus+       #x03)
(defconstant +esr-ec-dbus+       #x04)
(defconstant +esr-ec-divzero+    #x05)
(defconstant +esr-ec-fpu+        #x06)
(defconstant +esr-ec-privileged+ #x07)
(defconstant +esr-ec-stack-prot+ #x07)
(defconstant +esr-ec-dprot+      #x10)
(defconstant +esr-ec-iprot+      #x11)
(defconstant +esr-ec-dtlb-miss+  #x12)
(defconstant +esr-ec-itlb-miss+  #x13)

;;; ---- Internal pending exception codes (mb-exc) ----------------------------

(defconstant +exc-none+       0)
(defconstant +exc-illegal+    1)
(defconstant +exc-divzero+    2)
(defconstant +exc-fpu+        3)
(defconstant +exc-brk+        4)
(defconstant +exc-privileged+ 5)
(defconstant +exc-unaligned+  6)
(defconstant +exc-stack-prot+ 7)
(defconstant +exc-itlb-miss+  8)
(defconstant +exc-dtlb-miss+  9)
(defconstant +exc-iprot+      10)
(defconstant +exc-dprot+      11)
(defconstant +exc-ibus+       12)
(defconstant +exc-dbus+       13)
(defconstant +exc-fsl+        14)

(defexceptions microblaze :place (mb-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:divzero +exc-divzero+)
          (:fpu +exc-fpu+) (:brk +exc-brk+)
          (:privileged +exc-privileged+) (:unaligned +exc-unaligned+)
          (:stack-prot +exc-stack-prot+)
          (:itlb-miss +exc-itlb-miss+) (:dtlb-miss +exc-dtlb-miss+)
          (:iprot +exc-iprot+) (:dprot +exc-dprot+)
          (:ibus +exc-ibus+) (:dbus +exc-dbus+) (:fsl +exc-fsl+)))

(defregs microblaze
  (gpr :count 32 :width 32 :zero 0 :role :gpr :slot mb-r)
  (msr :width 32 :role :flags :codes (c dz cc) :slot mb-msr
       :fields ((be 0) (ie 1) (c 2) (bip 3) (fsl 4) (ice 5) (dz 6) (dce 7)
                (ee 8) (eip 9) (pvr 10) (um 11) (ums 12) (vm 13) (vms 14) (cc 31)))
  (ear :width 32 :slot mb-ear)
  (esr :width 32 :slot mb-esr)
  (fsr :width 32 :slot mb-fsr)
  (btr :width 32 :slot mb-btr)
  (edr :width 32 :slot mb-edr)
  (slr :width 32 :slot mb-slr)
  (shr :width 32 :slot mb-shr)
  (pid :width 32 :slot mb-pid)
  (zpr :width 32 :slot mb-zpr)
  (tlbx :width 32 :slot mb-tlbx)
  (tlblo :width 32 :slot mb-tlblo)
  (tlbhi :width 32 :slot mb-tlbhi))

;; MicroBlaze has both delay-slot branches (branch-to) and non-delay branches (branch-now)
(defcontrol microblaze :pc (mb-pc cpu) :npc (mb-npc cpu) :nnpc (mb-nnpc cpu)
  :taken (mb-jmp cpu) :delay 1 :addr-width 32 :insn-bytes 4 :rel-base :pc
  :carried ((mb-jmp cpu) (mb-imm-valid cpu)))

(defmem microblaze :order :be :addr-width 32)

;;; ---- Privilege and MSR mode-transition macros -----------------------------

(defmacro mb-priv-check (&body body)
  "Execute BODY only in kernel mode (MSR.UM = 0); raise :privileged in user mode."
  `(if (/= (reg-field msr um) 0)
       (raise :privileged)
       (progn ,@body)))

(defmacro mb-msr-enter-mode (&key (set 0) (clear 0))
  "Save UM->UMS and VM->VMS, clear UM and VM, apply SET/CLEAR masks, keeping CC=C."
  `(let* ((old (reg msr))
          (um (bit-at old 11))
          (vm (bit-at old 13))
          (cleared (logandc2 old (logior #x7800 ,clear)))
          (next (logior cleared (ash um 12) (ash vm 14) ,set)))
     (set-reg msr (dpb (bit-at next 2) (byte 1 31) next))))

(defmacro mb-msr-return-mode (&key (set 0) (clear 0))
  "Restore UM<-UMS and VM<-VMS, apply SET/CLEAR masks, keeping CC=C."
  `(let* ((old (reg msr))
          (ums (bit-at old 12))
          (vms (bit-at old 14))
          (cleared (logandc2 old (logior #x2800 ,clear)))
          (next (logior cleared (ash ums 11) (ash vms 13) ,set)))
     (set-reg msr (dpb (bit-at next 2) (byte 1 31) next))))

;;; ---- endianness-aware physical memory accessors (mbeb vs mbel, plus rev) --

(defun mb-load (n addr)
  "Load N-bit value from physical ADDR in the active MicroBlaze model's native byte order."
  (declare (type (unsigned-byte 8) n) (type (unsigned-byte 32) addr))
  (with-isa (microblaze)
    (feature-case
      (:little-endian
       (case n
         (8 (mem-read 8 addr :le))
         (16 (mem-read 16 addr :le))
         (t (mem-read 32 addr :le))))
      (t
       (case n
         (8 (mem-read 8 addr :be))
         (16 (mem-read 16 addr :be))
         (t (mem-read 32 addr :be)))))))

(defun mb-load-rev (n addr)
  "Load N-bit value from physical ADDR in the reversed byte order (lbur/lhur/lwr)."
  (declare (type (unsigned-byte 8) n) (type (unsigned-byte 32) addr))
  (with-isa (microblaze)
    (feature-case
      (:little-endian
       (case n
         (8 (mem-read 8 addr :be))
         (16 (mem-read 16 addr :be))
         (t (mem-read 32 addr :be))))
      (t
       (case n
         (8 (mem-read 8 addr :le))
         (16 (mem-read 16 addr :le))
         (t (mem-read 32 addr :le)))))))

(defun mb-store (n addr val)
  "Store N-bit VAL to physical ADDR in the active MicroBlaze model's native byte order."
  (declare (type (unsigned-byte 8) n) (type (unsigned-byte 32) addr val))
  (with-isa (microblaze)
    (feature-case
      (:little-endian
       (case n
         (8 (mem-write 8 addr (wrap 8 val) :le))
         (16 (mem-write 16 addr (wrap 16 val) :le))
         (t (mem-write 32 addr (wrap 32 val) :le))))
      (t
       (case n
         (8 (mem-write 8 addr (wrap 8 val) :be))
         (16 (mem-write 16 addr (wrap 16 val) :be))
         (t (mem-write 32 addr (wrap 32 val) :be))))))
  nil)

(defun mb-store-rev (n addr val)
  "Store N-bit VAL to physical ADDR in the reversed byte order (sbr/shr/swr)."
  (declare (type (unsigned-byte 8) n) (type (unsigned-byte 32) addr val))
  (with-isa (microblaze)
    (feature-case
      (:little-endian
       (case n
         (8 (mem-write 8 addr (wrap 8 val) :be))
         (16 (mem-write 16 addr (wrap 16 val) :be))
         (t (mem-write 32 addr (wrap 32 val) :be))))
      (t
       (case n
         (8 (mem-write 8 addr (wrap 8 val) :le))
         (16 (mem-write 16 addr (wrap 16 val) :le))
         (t (mem-write 32 addr (wrap 32 val) :le))))))
  nil)

;;; ---- IMM prefix, MSR Carry mirror and FPU flag helpers --------------------

(defun mb-typeb-imm (cpu imm16)
  "Combine latched IMM upper 16 bits with IMM16 when imm-valid=1, else sign-extend IMM16."
  (declare (type microblaze cpu) (type (unsigned-byte 16) imm16))
  (if (/= (mb-imm-valid cpu) 0)
      (logior (mb-imm-val cpu) imm16)
      (wrap 32 (sext 16 imm16))))

(defmacro mb-set-carry (cval)
  "Update both MSR.C (bit 2) and its mirror MSR.CC (bit 31)."
  `(let ((cv (logand ,cval 1)))
     (set-reg-fields msr c cv cc cv)))

(defun mb-fp-accrue (cpu cflags)
  "Accrue core float flags (NV=1 DZ=2 OF=4 UF=8) into FSR ([MBREF] FSR); trap when EE=1."
  (declare (type microblaze cpu) (type (unsigned-byte 8) cflags))
  (let ((bits (logior (if (/= (logand cflags 1) 0) #x10 0)  ; IO (bit 4)
                      (if (/= (logand cflags 2) 0) #x08 0)  ; DZ (bit 3)
                      (if (/= (logand cflags 4) 0) #x04 0)  ; OF (bit 2)
                      (if (/= (logand cflags 8) 0) #x02 0)))) ; UF (bit 1)
    (setf (mb-fsr cpu) (logior (mb-fsr cpu) bits))
    (when (and (/= bits 0) (/= (logand (mb-msr cpu) #x100) 0))
      (with-isa (microblaze) (raise :fpu))))
  nil)
