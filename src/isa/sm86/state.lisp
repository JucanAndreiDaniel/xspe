;;;; state.lisp - the state of one SM86 warp, and the accessors every semantics body uses.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One warp of an Ampere shader (the Switch 2's GPU), as SM53's
;;;; (src/isa/sm53/state.lisp): +WARP+ (32) lanes run each instruction
;;;; together. Each lane has R0-R254 and RZ (255), P0-P6 and PT (7), and its
;;;; local memory. The warp shares the uniform registers UR0-UR62 and URZ
;;;; (63), the uniform predicates UP0-UP6 and UPT (7), the pc, the active
;;;; mask, the constant buffers and the block's shared memory. SM86 has no
;;;; condition code: carries are predicates (IADD3's p and q). Instruction
;;;; words are 128 bits; the scheduling bits (105-125: stall, yield, the
;;;; barriers, wait, reuse) change nothing a body computes.
;;;;
;;;; Where the warp width is used (for the transpiler): +WARP+ sizes the
;;;; lane arrays; SM86-STEP (exec.lisp) runs a body once for each active
;;;; lane, with (sm86-lane cpu) the lane, so a body is one lane's semantics.
;;;; A uniform instruction (UIADD3 ...) reads and writes the shared uniform
;;;; registers, the same value in every lane. The warp instructions (SHFL,
;;;; VOTE, MATCH, REDUX, BAR) are the only bodies that read other lanes
;;;; (LANE-GPR), and they loop over +WARP+ lanes themselves.
;;;;
;;;; No body is written yet: gen/stubs.lisp has each form's Sail.

(in-package :isa.sm86)

(defisa sm86 :width 128 :endian :little :state sm86
  :doc "NVIDIA Ampere (SM86) shaders: scaffolds from ScarletNX's Sail, docs/a64-from-sail.md")

(defconstant +warp+ 32)
(defconstant +cb-words+ 16384)          ; 64 KiB a bank, 32 banks (the bank field is 5 bits)
(defconstant +shared-words+ 25600)      ; 100 KiB
(defconstant +local-words+ 4096)        ; 16 KiB a lane

(defstruct (sm86 (:conc-name sm86-))
  (r (make-array (* 32 256) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8192)))
  (p8 (make-array (* 32 8) :element-type '(unsigned-byte 1) :initial-element 0)
   :type (simple-array (unsigned-byte 1) (256)))
  (ur (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (up8 (make-array 8 :element-type '(unsigned-byte 1) :initial-element 0)
   :type (simple-array (unsigned-byte 1) (8)))
  (cb (make-array (* 32 16384) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (524288)))
  (shared (make-array 25600 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (25600)))
  (local (make-array (* 32 4096) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (131072)))
  (lane 0 :type (unsigned-byte 5))
  (mask #xFFFFFFFF :type (unsigned-byte 32))
  (pc 0 :type (unsigned-byte 64))
  (npc 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8)))

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)

;;; registers and predicates of the lane, and the uniform ones of the warp
(defmacro lane-gpr (lane n) `(aref (sm86-r cpu) (+ (* ,lane 256) ,n)))
(defmacro gpr (n) `(lane-gpr (sm86-lane cpu) ,n))
(defmacro set-gpr (n v) `(unless (= ,n 255) (setf (gpr ,n) ,v)))
(defmacro pred-at (n) `(aref (sm86-p8 cpu) (+ (* (sm86-lane cpu) 8) ,n)))
(defmacro pred (n) `(if (= ,n 7) 1 (pred-at ,n)))
(defmacro set-pred (n v) `(unless (= ,n 7) (setf (pred-at ,n) ,v)))
(defmacro ugpr (n) `(aref (sm86-ur cpu) ,n))
(defmacro set-ugpr (n v) `(unless (= ,n 63) (setf (ugpr ,n) ,v)))
(defmacro upred (n) `(if (= ,n 7) 1 (aref (sm86-up8 cpu) ,n)))

;;; c[bank][offset]: the word at a byte offset (its low 2 bits ignored)
(defmacro cbuf (bank offset)
  `(aref (sm86-cb cpu) (+ (* ,bank +cb-words+) (wrap 14 (ash ,offset -2)))))

;;; global memory, little-endian, modulo 2^32 (as SM53's)
(defmacro gl-load (n a) `(bswap ,n (mem-read ,n ,a)))
(defmacro gl-store (n a v) `(mem-write ,n ,a (bswap ,n (wrap ,n ,v))))
