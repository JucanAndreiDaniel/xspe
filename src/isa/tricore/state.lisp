;;;; state.lisp - Infineon TriCore architected state, flags, immediates, CSFR and CSA helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Architected state:
;;;;   d[0..15]    16 x 32-bit general-purpose data registers (E0..E14 are even/odd 64-bit pairs)
;;;;   a[0..15]    16 x 32-bit general-purpose address registers (A10=SP, A11=RA, A15=implicit base)
;;;;   psw         32-bit Program Status Word: C(31), V(30), SV(29), AV(28), SAV(27), IO(11..10), IS(9),
;;;;               PRS(8..7), CDE(6), CDC(5..0)
;;;;   pcxi/fcx/lcx Context Save Area (CSA) link registers
;;;;   csfr        Core Special Function Registers (word-indexed by offset >> 2, 16384 slots)
;;;;   pc, npc     32-bit program counter and next PC

(in-package :isa.tricore)

(defstruct (tricore (:conc-name tricore-))
  (d (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (a (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (psw #x00000B80 :type (unsigned-byte 32)) ; Supervisor mode (IO=2), IS=1, PRS=3
  (pcxi 0 :type (unsigned-byte 32))
  (fcx 0 :type (unsigned-byte 32))
  (lcx 0 :type (unsigned-byte 32))
  (syscon 0 :type (unsigned-byte 32))
  (btv 0 :type (unsigned-byte 32))
  (biv 0 :type (unsigned-byte 32))
  (icr 0 :type (unsigned-byte 32))
  (isp 0 :type (unsigned-byte 32))
  (cpu-id 0 :type (unsigned-byte 32))
  (core-id 0 :type (unsigned-byte 32))
  ;; TC1.6 MPU: 16 data protection range pairs (DPR0_L..DPR15_U), 8 code pairs (CPR0_L..CPR7_U)
  (dprs (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (cprs (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  ;; Protection set enable masks per PRS (0..3): DPRE_0..3, DPWE_0..3, CPXE_0..3
  (dpre (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (dpwe (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (cpxe (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (csfr (make-array 16384 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16384)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8))
  (tin 0 :type (unsigned-byte 8))
  (stop 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8))
  (sys-mode 0 :type (unsigned-byte 8)))

;;; TriCore trap classes (architectural class = exc - 1 for 1..8) plus control codes
(defconstant +exc-none+ 0)
(defconstant +exc-mmu+ 1)       ; Trap Class 0: MMU
(defconstant +exc-prot+ 2)      ; Trap Class 1: Internal Protection
(defconstant +exc-inst+ 3)      ; Trap Class 2: Instruction Errors
(defconstant +exc-ctx+ 4)       ; Trap Class 3: Context Management
(defconstant +exc-bus+ 5)       ; Trap Class 4: System Bus & Peripheral Errors
(defconstant +exc-assert+ 6)    ; Trap Class 5: Assertion Traps
(defconstant +exc-syscall+ 7)   ; Trap Class 6: System Call
(defconstant +exc-nmi+ 8)       ; Trap Class 7: Non-Maskable Interrupt
(defconstant +exc-debug+ 9)     ; OCDS Debug event
(defconstant +exc-refused+ 16)
(defconstant +refused-undescribed+ 1)

;;; Trap Identification Numbers (TIN) [TC16ARCH] Vol. 1 Ch. 6
(defconstant +tin-priv+ 1)      ; Class 1: Privileged Instruction
(defconstant +tin-mpr+ 2)       ; Class 1: Memory Protection Read
(defconstant +tin-mpw+ 3)       ; Class 1: Memory Protection Write
(defconstant +tin-mpx+ 4)       ; Class 1: Memory Protection Execution
(defconstant +tin-fcd+ 1)       ; Class 3: Free Context List Depletion
(defconstant +tin-fcu+ 3)       ; Class 3: Free Context List Underflow
(defconstant +tin-csu+ 4)       ; Class 3: Context List Underflow
(defconstant +tin-ctyp+ 5)      ; Class 3: Context Type Error
(defconstant +tin-ovf+ 1)       ; Class 5: Arithmetic Overflow (TRAPV)
(defconstant +tin-sovf+ 2)      ; Class 5: Sticky Arithmetic Overflow (TRAPSV)

;;; Architectural CSFR bit masks [TC16ARCH] Vol. 1
(defconstant +syscon-fcdsf+ #x00000001)
(defconstant +syscon-proten+ #x00000002)
(defconstant +syscon-tproten+ #x00000004)
(defconstant +icr-ccpn-mask+ #x000000FF)
(defconstant +icr-ie-bit+ #x00008000)       ; TC1.6 ICR.IE (bit 15)
(defconstant +icr-pipn-shift+ 16)           ; ICR.PIPN[23:16]
(defconstant +pcxi-pcx-mask+ #x000FFFFF)    ; PCXS[19:16] | PCXO[15:0]
(defconstant +pcxi-ul-bit+ #x00100000)      ; TC1.6 PCXI.UL (bit 20)
(defconstant +pcxi-pie-bit+ #x00200000)     ; TC1.6 PCXI.PIE (bit 21)
(defconstant +pcxi-pcpn-shift+ 22)          ; TC1.6 PCXI.PCPN[29:22]

(defregs tricore
  (d :count 16 :width 32 :role :gpr :slot tricore-d)
  (a :count 16 :width 32 :slot tricore-a)
  (psw :width 32 :role :flags :codes (sav av sv v c) :slot tricore-psw
       :fields ((cdc 0 6) (cde 6) (prs 7 2) (is 9) (io 10 2)
                (sav 27) (av 28) (sv 29) (v 30) (c 31))))

(defcontrol tricore :pc (tricore-pc cpu) :npc (tricore-npc cpu) :addr-width 32 :insn-bytes :variable :rel-base :pc)
(defmem tricore :order :le :addr-width 32)

(defexceptions tricore :place (tricore-exc cpu)
  :exit (return-from tc-sem 0)
  :kinds ((:page-fault +exc-mmu+)
          (:protection +exc-prot+)
          (:illegal +exc-inst+)
          (:context +exc-ctx+)
          (:bus-error +exc-bus+)
          (:overflow +exc-assert+)
          (:syscall +exc-syscall+)
          (:nmi +exc-nmi+)
          (:debug +exc-debug+)
          (:not-described +exc-refused+)))

(defmacro refuse (what)
  `(progn (setf (tricore-refused cpu) ,what) (raise :not-described)))

(defmacro tc-load (n a) `(with-isa (tricore) (mem ,n ,a)))
(defmacro tc-store (n a v) `(with-isa (tricore) (set-mem ,n ,a ,v)))

;;; ---- Register accessors (32-bit D/A and 64-bit E pairs) --------------------

(defmacro gd (r) `(reg d ,r))
(defmacro gds (r) `(sext 32 (reg d ,r)))
(defmacro set-d (r v) `(set-reg d ,r (wrap 32 ,v)))

(defmacro ga (r) `(reg a ,r))
(defmacro set-a (r v) `(set-reg a ,r (wrap 32 ,v)))

;; 64-bit extended data register E[r] = (D[r+1] << 32) | D[r] (r even)
(defmacro ge (r)
  (let ((rv (gensym "R")))
    `(let ((,rv (logand ,r 14)))
       (logior (ash (reg d (logior ,rv 1)) 32) (reg d ,rv)))))
(defmacro set-e (r v)
  (let ((rv (gensym "R")) (vv (gensym "V")))
    `(let ((,rv (logand ,r 14)) (,vv (wrap 64 ,v)))
       (set-reg d ,rv (wrap 32 ,vv))
       (set-reg d (logior ,rv 1) (bit-field ,vv 32 32)))))

;;; ---- Split-immediate reconstruction helpers --------------------------------

;; ABS / ABSB 18-bit address: seg = off18[17:14] = off183, low 14 = off182:off181:off180
(defmacro tc-abs18 ()
  `(logior (ash off183 28) (ash off182 10) (ash off181 6) off180))

;; BO signed 10-bit offset: off101[3:0] << 6 | off100[5:0]
(defmacro tc-off10 ()
  `(sext 10 (logior (ash off101 6) off100)))

;; BOL signed 16-bit offset: off162[5:0] << 10 | off161[3:0] << 6 | off160[5:0]
(defmacro tc-off16 ()
  `(sext 16 (logior (ash off162 10) (ash off161 6) off160)))

;; B signed 24-bit halfword displacement: disp241[7:0] << 16 | disp240[15:0]
(defmacro tc-disp24 ()
  `(sext 24 (logior (ash disp241 16) disp240)))

;; B absolute 24-bit target (JA/JLA/CALLA/FCALLA): seg in bits 23..20 -> 31..28, low 20 << 1
(defmacro tc-abs24 ()
  `(let ((d (logior (ash disp241 16) disp240)))
     (logior (ash (bit-field d 20 4) 28) (ash (bit-field d 0 20) 1))))

;; BRN 5-bit bit position: (n1 << 4) | n0
(defmacro tc-brn-n () `(logior (ash n1 4) n0))

;;; ---- PSW arithmetic flag helpers -------------------------------------------

(defun tc-update-v-av (cpu v-bit av-bit)
  "Update PSW V, SV (sticky), AV, SAV (sticky)."
  (declare (type tricore cpu) (type (unsigned-byte 1) v-bit av-bit))
  (let* ((p (tricore-psw cpu))
         (sv (logior (bit-at p 29) v-bit))
         (sav (logior (bit-at p 27) av-bit)))
    (setf (tricore-psw cpu)
          (logior (logand p #x87FFFFFF)
                  (ash v-bit 30) (ash sv 29) (ash av-bit 28) (ash sav 27))))
  0)

(defun tc-update-c-v-av (cpu c-bit v-bit av-bit)
  "Update PSW C, V, SV, AV, SAV."
  (declare (type tricore cpu) (type (unsigned-byte 1) c-bit v-bit av-bit))
  (let* ((p (tricore-psw cpu))
         (sv (logior (bit-at p 29) v-bit))
         (sav (logior (bit-at p 27) av-bit)))
    (setf (tricore-psw cpu)
          (logior (logand p #x07FFFFFF)
                  (ash c-bit 31) (ash v-bit 30) (ash sv 29) (ash av-bit 28) (ash sav 27))))
  0)

(defun tc-av-of (res)
  "TriCore Advance Overflow bit: bit 31 XOR bit 30 of RES."
  (declare (type (unsigned-byte 32) res))
  (logxor (bit-at res 31) (bit-at res 30)))

(defun tc-sat32s (val)
  (declare (type (signed-byte 64) val))
  (cond ((> val 2147483647) 2147483647)
        ((< val -2147483648) #x80000000)
        (t (wrap 32 val))))

(defun tc-sat32u (val)
  (declare (type (signed-byte 64) val))
  (cond ((> val #xFFFFFFFF) #xFFFFFFFF)
        ((< val 0) 0)
        (t (wrap 32 val))))

;; Shared DEFSEMANTICS wrapper in the 32-bit ISA of one of the loaded models
(defmacro def-tc-semantics (name params &body body)
  `(defsemantics ,(tc-model-isa (first *tc-models*) 32) ,name ,params ,@body))
