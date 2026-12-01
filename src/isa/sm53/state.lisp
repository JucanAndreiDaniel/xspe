;;;; state.lisp - the state of one SM53 lane and of its warp, in the normalized vocabulary (docs/norm.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A Maxwell shader runs in warps of +WARP+ (32) lanes, which run each
;;;; instruction together. The ISA's state (SM53, what every semantics body
;;;; sees as CPU) is one lane: 255 general registers R0-R254 of 32 bits and
;;;; RZ (255), which reads 0 and drops writes; the predicates, one 8-bit
;;;; register: P0-P6 its bits 0-6, PT (7) its bit 7, which is always 1; the condition code (CC: zero,
;;;; sign, carry, overflow), a flags register; its local memory; and the pc.
;;;; The register and predicate numbers are those of ScarletNX's decoder
;;;; (src/nx/gpu/shader/decode.c, forms.c).
;;;;
;;;; The warp (SM53-WARP) holds its lanes, the active mask (a bit per lane)
;;;; and the pc. What all lanes of a draw or a block share is global state:
;;;; the bound constant buffers c[0]..c[31] (*SM53-CB*: the bank is a 5-bit
;;;; field, a bank never bound reads 0) and the block's shared memory
;;;; (*SM53-SHARED*).
;;;;
;;;; Where the warp width is used (for the transpiler): +WARP+ sizes the
;;;; warp's lane array; SM53-WARP-STEP (exec.lisp) runs a body once for each
;;;; active lane, with that lane's state as CPU. A body reads and writes its
;;;; own lane only (REG, PRED, CC's fields, LOCAL-WORD) and the shared state,
;;;; so it is one lane's semantics, which isel reads as it is. The warp
;;;; instructions (SHFL, VOTE, BAR, not written yet) are the only ones that
;;;; read other lanes, and they will take the warp.
;;;;
;;;; Memory: global memory is the core's guest memory, little-endian
;;;; (DEFMEM: MEM and SET-MEM), at 64-bit addresses that the core takes
;;;; modulo 2^32. Shared memory is +SHARED-WORDS+ words (48 KiB), local
;;;; memory +LOCAL-WORDS+ words a lane (ScarletNX's LocalWords is the
;;;; program's own size; 16 KiB here). Textures and attributes are not
;;;; described yet.

(in-package :isa.sm53)

(defisa sm53 :width 64 :endian :little :state sm53
  :doc "NVIDIA Maxwell (SM53) shaders: scaffolds from ScarletNX's Sail, docs/a64-from-sail.md")

(defconstant +warp+ 32)                 ; the lanes of a warp
(defconstant +cb-words+ 16384)          ; 64 KiB a bank, 32 banks (the bank field is 5 bits)
(defconstant +shared-words+ 12288)      ; 48 KiB
(defconstant +local-words+ 4096)        ; 16 KiB a lane

;;; one lane
(defstruct (sm53 (:conc-name sm53-))
  (r (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (256)))
  (pr #x80 :type (unsigned-byte 8))     ; P0-P6 at bits 0-6, PT at bit 7 (always 1)
  (cc 0 :type (unsigned-byte 4))
  (local (make-array 4096 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4096)))
  (lane 0 :type (unsigned-byte 5))      ; its place in the warp
  (pc 0 :type (unsigned-byte 64))
  (npc 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8)))

;;; the warp
(defstruct (sm53-warp (:conc-name sm53-warp-))
  (lanes (let ((v (make-array 32)))
           (dotimes (i 32 v) (setf (aref v i) (make-sm53 :lane i))))
   :type (simple-array sm53 (32)))
  (mask #xFFFFFFFF :type (unsigned-byte 32)) ; the active lanes
  (pc 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8)))       ; a lane's exception, left for the run loop

;;; what the lanes share: the constant buffers and the block's shared memory
(declaim (type (simple-array (unsigned-byte 32) (524288)) *sm53-cb*)
         (type (simple-array (unsigned-byte 32) (12288)) *sm53-shared*))
(defvar *sm53-cb* (make-array (* 32 16384) :element-type '(unsigned-byte 32) :initial-element 0))
(defvar *sm53-shared* (make-array 12288 :element-type '(unsigned-byte 32) :initial-element 0))

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)

;;; the register files (docs/norm.md, topics 1 and 2): RZ is a zero
;;; register; the predicates are one register, P0-P6 its bits 0-6 and PT
;;; its bit 7, which is 1 and which no write changes
(defregs sm53
  (gpr :count 256 :width 32 :zero 255 :role :gpr :slot sm53-r)
  (pr :width 8 :slot sm53-pr :fields ((p 0 1 :count 8)))
  ;; the translator's cc_z cc_s cc_c cc_o
  (cc :width 4 :role :flags :slot sm53-cc :fields ((zf 0) (sf 1) (cf 2) (of 3))))

(defexceptions sm53 :place (sm53-exc cpu) :kinds ((:illegal +exc-illegal+)))

;; a branch's target counts from the next instruction (Maxwell's BRA)
(defcontrol sm53 :pc (sm53-pc cpu) :npc (sm53-npc cpu) :addr-width 64 :insn-bytes 8 :rel-base :next)

(defmem sm53 :order :le :addr-width 64)

;;; predicate n: a bit of PR. PT (7) is bit 7, which is always 1. A read of
;;; PT is true with no read of PR: (pred 7) is 1 when the body expands, and
;;; a field index is tested for 7 first, which a recompiler folds where the
;;; field is known. (set-pred 7 v) is nothing, and a write to another index
;;; changes only its own bit.
(defmacro pred (n)
  (cond ((eql n 7) 1)
        ((integerp n) `(reg-field pr p ,n))
        (t (let ((g (gensym "N"))) `(let ((,g ,n)) (if (= ,g 7) 1 (reg-field pr p ,g)))))))
(defmacro set-pred (n v)
  (cond ((eql n 7) nil)
        ((integerp n) `(set-reg-field pr (p ,n) ,v))
        (t `(unless (= ,n 7) (set-reg-field pr (p ,n) ,v)))))
;; predicate n, negated by neg (a 1-bit field)
(defmacro pred-neg (n neg) `(logxor (pred ,n) ,neg))

;;; c[bank][offset]: the word at a byte offset (its low 2 bits ignored)
(defmacro cbuf (bank offset)
  `(aref *sm53-cb* (+ (* ,bank +cb-words+) (wrap 14 (ash ,offset -2)))))

;;; shared memory (a word index, wrapped to the array) and the lane's local memory
(defmacro shared-word (i) `(aref *sm53-shared* (mod ,i +shared-words+)))
(defmacro local-word (i) `(aref (sm53-local cpu) (mod ,i +local-words+)))

;;; the second operand of the _R, _C and _I forms (emit_int.c shader_integer_right):
;;; Rb; c[cbuf-bank][cbuf-offset * 4]; the 19-bit imm with imm-sign above it
(defmacro b-reg () `(reg gpr rb))
(defmacro b-cbuf () `(cbuf cbuf-bank (* cbuf-offset 4)))
(defmacro b-imm () `(wrap 32 (sext 20 (logior (ash imm-sign 19) imm))))
