;;;; state.lisp - NEC V810 / VUE architected state, PSW/system registers, conditions and helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 32 32-bit GPRs (r0 hardwired 0, r3=sp, r4=gp, r5=tp, r30=mul/div hi/rem, r31=lp),
;;;; 32 System Registers (EIPC, EIPSW, FEPC, FEPSW, ECR, PSW, PIR, TKCW, CHCW, ADTRE),
;;;; 32-bit little-endian memory & I/O space, mixed 16/32-bit instructions (zero delay slots).

(in-package :isa.v810)

(defisa v810 :width 32 :endian :little :state v810
  :doc "NEC V810 (uPD70732) and VUE 32-bit little-endian RISC")

(defstruct (v810 (:conc-name v810-))
  (r (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (sr (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8))
  (trap-vec 0 :type (unsigned-byte 8)))

;; System Register indices
(defconstant +sr-eipc+  0)
(defconstant +sr-eipsw+ 1)
(defconstant +sr-fepc+  2)
(defconstant +sr-fepsw+ 3)
(defconstant +sr-ecr+   4)
(defconstant +sr-psw+   5)
(defconstant +sr-pir+   6)
(defconstant +sr-tkcw+  7)
(defconstant +sr-chcw+  24)
(defconstant +sr-adtre+ 25)

;; PSW bits
(defconstant +psw-z+   #x00000001)
(defconstant +psw-s+   #x00000002)
(defconstant +psw-ov+  #x00000004)
(defconstant +psw-cy+  #x00000008)
(defconstant +psw-fpr+ #x00000010)
(defconstant +psw-fud+ #x00000020)
(defconstant +psw-fov+ #x00000040)
(defconstant +psw-fzd+ #x00000080)
(defconstant +psw-fiv+ #x00000100)
(defconstant +psw-fro+ #x00000200)
(defconstant +psw-id+  #x00001000)
(defconstant +psw-ae+  #x00002000)
(defconstant +psw-ep+    #x00004000)
(defconstant +psw-np+    #x00008000)
(defconstant +psw-imask+ #x000F0000)

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-trap+ 2)
(defconstant +exc-divide-zero+ 3)
(defconstant +exc-halt+ 4)

(defexceptions v810 :place (v810-exc cpu)
  :kinds ((:illegal +exc-illegal+)
          (:trap +exc-trap+)
          (:divide-zero +exc-divide-zero+)
          (:halt +exc-halt+)))

(defregs v810
  (gpr :count 32 :width 32 :zero 0 :role :gpr :slot v810-r)
  (sr :count 32 :width 32 :slot v810-sr))

(defcontrol v810 :pc (v810-pc cpu) :npc (v810-npc cpu)
  :delay 0 :addr-width 32 :insn-bytes :variable :rel-base :pc)

(defmem v810 :order :le :addr-width 32)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *v810-io-bus* nil))

(defmacro v810-load (n a) `(with-isa (v810) (mem ,n ,a)))
(defmacro v810-store (n a v) `(with-isa (v810) (set-mem ,n ,a ,v)))
(defmacro v810-io-load (n a)
  (if *v810-io-bus*
      `(,(ecase n (8 'v810-io-read8) (16 'v810-io-read16) (32 'v810-io-read32)) ,a)
      `(v810-load ,n ,a)))
(defmacro v810-io-store (n a v)
  (if *v810-io-bus*
      `(,(ecase n (8 'v810-io-write8) (16 'v810-io-write16) (32 'v810-io-write32)) ,a ,v)
      `(v810-store ,n ,a ,v)))

;;; ---- System register & PSW helpers -----------------------------------------

(defsemantics v810 v810-sr-read ((regid (unsigned-byte 8)))
  "Read V810 system register REGID (PIR and TKCW return fixed values)."
  (let ((i (logand regid 31)))
    (case i
      (6 #x00005346) ; PIR (V810 processor ID)
      (7 #x000000E0) ; TKCW
      (t (reg sr i)))))

(defsemantics v810 v810-sr-write ((regid (unsigned-byte 8)) (val (unsigned-byte 32)))
  "Write V810 system register REGID (ECR, PIR, TKCW read-only; PSW masked)."
  (let ((i (logand regid 31))
        (v (wrap 32 val)))
    (case i
      (4 nil) ; ECR read-only
      (6 nil) ; PIR read-only
      (7 nil) ; TKCW read-only
      (5 (set-reg sr 5 (logand v #x000FF3FF)))
      (t (set-reg sr i v))))
  nil)

(defsemantics v810 v810-psw ()
  "Read V810 PSW (system register 5)."
  (reg sr +sr-psw+))

(defsemantics v810 v810-set-zso ((res (unsigned-byte 32)) (ov (unsigned-byte 1)))
  "Update PSW Z, S, OV while preserving CY and upper bits."
  (let ((r (wrap 32 res))
        (keep (logand (reg sr +sr-psw+) #xFFFFFFF8)))
    (set-reg sr +sr-psw+
             (logior keep
                     (b2i (= r 0))
                     (ash (bit-at r 31) 1)
                     (ash (logand ov 1) 2))))
  nil)

(defsemantics v810 v810-set-zsoc ((res (unsigned-byte 32)) (ov (unsigned-byte 1)) (cy (unsigned-byte 1)))
  "Update PSW Z, S, OV, CY while preserving upper bits."
  (let ((r (wrap 32 res))
        (keep (logand (reg sr +sr-psw+) #xFFFFFFF0)))
    (set-reg sr +sr-psw+
             (logior keep
                     (b2i (= r 0))
                     (ash (bit-at r 31) 1)
                     (ash (logand ov 1) 2)
                     (ash (logand cy 1) 3))))
  nil)

(defsemantics v810 v810-eval-cond ((cond4 (unsigned-byte 4)))
  "Evaluate 4-bit V810 branch/SETF condition against PSW Z/S/OV/CY -> 0 or 1."
  (let* ((psw (reg sr +sr-psw+))
         (z (bit-at psw 0)) (s (bit-at psw 1)) (ov (bit-at psw 2)) (cy (bit-at psw 3))
         (sxov (logxor s ov))
         (low (case (logand cond4 7)
                (0 ov)                ; V  / NV
                (1 cy)                ; L  / NL
                (2 z)                 ; E  / NE
                (3 (logior cy z))     ; NH / H
                (4 s)                 ; N  / P
                (5 1)                 ; BR / NOP
                (6 sxov)              ; LT / GE
                (t (logior sxov z))))) ; LE / GT
    (if (logbitp 3 cond4) (logxor 1 low) low)))

(defsemantics v810 v810-fp-accrue ((cflags (unsigned-byte 8)))
  "Accrue core IEEE float flags (NV=1 DZ=2 OF=4 UF=8 NX=16) into PSW[8:4]."
  (let ((bits (logior (if (/= (logand cflags 16) 0) +psw-fpr+ 0)
                      (if (/= (logand cflags 8)  0) +psw-fud+ 0)
                      (if (/= (logand cflags 4)  0) +psw-fov+ 0)
                      (if (/= (logand cflags 2)  0) +psw-fzd+ 0)
                      (if (/= (logand cflags 1)  0) +psw-fiv+ 0))))
    (set-reg sr +sr-psw+ (logior (reg sr +sr-psw+) bits)))
  nil)
