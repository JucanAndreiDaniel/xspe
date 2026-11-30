;;;; state.lisp - the state of one SM53 thread, and the accessors every semantics body uses.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One warp of a Maxwell shader: +WARP+ (32) threads, the lanes, which run
;;;; each instruction together. Each lane has 255 general registers R0-R254
;;;; of 32 bits and RZ (255), which reads 0 and drops writes; 7 predicates
;;;; P0-P6 and PT (7), which reads true and drops writes; the condition code
;;;; (CC: zero, sign, carry, overflow); and its local memory. The warp shares
;;;; the pc, the active mask (a bit per lane), the bound constant buffers
;;;; c[0]..c[31] (the bank is a 5-bit field; a bank never bound reads 0) and
;;;; the block's shared memory. The register and predicate numbers are those
;;;; of ScarletNX's decoder (src/nx/gpu/shader/decode.c, forms.c).
;;;;
;;;; Where the warp width is used (for the transpiler): +WARP+ sizes the
;;;; lane arrays here; SM53-STEP (exec.lisp) runs a body once for each active
;;;; lane, with (sm53-lane cpu) the lane; a body reads and writes its own lane
;;;; only, through GPR, PRED, CC and LOCAL, so it is one lane's semantics,
;;;; which isel reads as it is. The warp instructions (SHFL, VOTE, BAR, not
;;;; written yet) are the only bodies that read other lanes (LANE-GPR), and
;;;; they loop over +WARP+ lanes themselves.
;;;;
;;;; Memory: global memory is the core's guest memory, little-endian (as
;;;; RV64's, src/isa/rv64/state.lisp), addressed modulo 2^32 for now. Shared
;;;; memory is +SHARED-WORDS+ words (48 KiB), local memory +LOCAL-WORDS+
;;;; words a lane (ScarletNX's LocalWords is the program's own size; 16 KiB
;;;; here). Textures and attributes are not described yet.

(in-package :isa.sm53)

(defisa sm53 :width 64 :endian :little :state sm53
  :doc "NVIDIA Maxwell (SM53) shaders: scaffolds from ScarletNX's Sail, docs/a64-from-sail.md")

(defconstant +warp+ 32)                 ; the lanes of a warp
(defconstant +cb-banks+ 32)            ; the bank field is 5 bits; a bank never bound reads 0
(defconstant +cb-words+ 16384)          ; 64 KiB a bank
(defconstant +shared-words+ 12288)      ; 48 KiB
(defconstant +local-words+ 4096)        ; 16 KiB a lane

(defstruct (sm53 (:conc-name sm53-))
  (r (make-array (* 32 256) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8192)))
  (p8 (make-array (* 32 8) :element-type '(unsigned-byte 1) :initial-element 0)
   :type (simple-array (unsigned-byte 1) (256)))
  ;; CC of each lane: bit 0 zero, 1 sign, 2 carry, 3 overflow (the translator's cc_z cc_s cc_c cc_o)
  (cc (make-array 32 :element-type '(unsigned-byte 4) :initial-element 0)
   :type (simple-array (unsigned-byte 4) (32)))
  (cb (make-array (* 32 16384) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (524288)))
  (shared (make-array 12288 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (12288)))
  (local (make-array (* 32 4096) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (131072)))
  (lane 0 :type (unsigned-byte 5))      ; the lane a body runs for (SM53-STEP)
  (mask #xFFFFFFFF :type (unsigned-byte 32)) ; the active lanes
  (pc 0 :type (unsigned-byte 64))
  (npc 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8)))

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)

;;; registers of the lane: (gpr n) reads R[n]; RZ reads 0 because a write never reaches it
(defmacro lane-gpr (lane n) `(aref (sm53-r cpu) (+ (* ,lane 256) ,n)))
(defmacro gpr (n) `(lane-gpr (sm53-lane cpu) ,n))
(defmacro set-gpr (n v) `(unless (= ,n 255) (setf (gpr ,n) ,v)))

;;; predicates of the lane: PT (7) reads true
(defmacro pred-at (n) `(aref (sm53-p8 cpu) (+ (* (sm53-lane cpu) 8) ,n)))
(defmacro pred (n) `(if (= ,n 7) 1 (pred-at ,n)))
(defmacro set-pred (n v) `(unless (= ,n 7) (setf (pred-at ,n) ,v)))
;; predicate n, negated by neg (a 1-bit field)
(defmacro pred-neg (n neg) `(logxor (pred ,n) ,neg))

;;; the lane's condition code
(defmacro cc-bits () `(aref (sm53-cc cpu) (sm53-lane cpu)))
(defmacro cc-z () `(bit-at (cc-bits) 0))
(defmacro cc-c () `(bit-at (cc-bits) 2))
(defmacro set-cc (z s c o)
  `(setf (cc-bits) (logior ,z (ash ,s 1) (ash ,c 2) (ash ,o 3))))
;; Z, S and C; O keeps its value (IADD3)
(defmacro set-cc-zsc (z s c)
  `(setf (cc-bits) (logior ,z (ash ,s 1) (ash ,c 2) (logand (cc-bits) 8))))
;; Z and S of a logic result; C and O keep their values (registers.c shader_flags_logic_extended)
(defmacro set-cc-zs (z s)
  `(setf (cc-bits) (logior ,z (ash ,s 1) (logand (cc-bits) 12))))
;; the logic flags of v, with .X (x) the old Z ANDed in
(defmacro cc-logic (v x)
  (let ((r (gensym "V")))
    `(let ((,r ,v))
       (set-cc-zs (if (= ,x 1) (logand (b2i (= ,r 0)) (cc-z)) (b2i (= ,r 0))) (bit-at ,r 31)))))

;;; c[bank][offset]: the word at a byte offset (its low 2 bits ignored)
(defmacro cbuf (bank offset)
  `(aref (sm53-cb cpu) (+ (* ,bank +cb-words+) (wrap 14 (ash ,offset -2)))))

;;; global memory, little-endian
(defmacro gl-load (n a) `(bswap ,n (mem-read ,n ,a)))
(defmacro gl-store (n a v) `(mem-write ,n ,a (bswap ,n (wrap ,n ,v))))

;;; shared memory (a word index, wrapped to the array) and the lane's local memory
(defmacro shared-word (i) `(aref (sm53-shared cpu) (mod ,i +shared-words+)))
(defmacro local-word (i) `(aref (sm53-local cpu) (+ (* (sm53-lane cpu) +local-words+) (mod ,i +local-words+))))

;;; the second operand of the _R, _C and _I forms (emit_int.c shader_integer_right):
;;; Rb; c[cbuf-bank][cbuf-offset * 4]; the 19-bit imm with imm-sign above it
(defmacro b-reg () `(gpr rb))
(defmacro b-cbuf () `(cbuf cbuf-bank (* cbuf-offset 4)))
(defmacro b-imm () `(wrap 32 (sext 20 (logior (ash imm-sign 19) imm))))

;;; control flow
(defmacro branch-to (target) `(setf (sm53-npc cpu) (wrap 64 ,target)))
