;;;; state.lisp - the state of one SM53 thread, and the accessors every semantics body uses.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One thread of a Maxwell shader: 255 general registers R0-R254 of 32 bits
;;;; and RZ (255), which reads 0 and drops writes; 7 predicates P0-P6 and PT
;;;; (7), which reads true and drops writes; the condition code (CC: zero,
;;;; sign, carry, overflow); the bound constant buffers c[0]..c[17] (the bank
;;;; is a 5-bit field: 32 banks, those never bound read 0); and a pc in
;;;; instruction words of 64 bits. The register and predicate numbers are
;;;; those of ScarletNX's decoder (src/nx/gpu/shader/decode.c, forms.c).
;;;;
;;;; Memory: global memory is the core's guest memory, little-endian (as
;;;; RV64's, src/isa/rv64/state.lisp), addressed modulo 2^32 for now. Shared
;;;; and local memory, textures, attributes and warp operations are not
;;;; described yet.

(in-package :isa.sm53)

(defisa sm53 :width 64 :endian :little :state sm53
  :doc "NVIDIA Maxwell (SM53) shaders: scaffolds from ScarletNX's Sail, docs/a64-from-sail.md")

(defconstant +cb-banks+ 32)          ; the bank field is 5 bits; a bank never bound reads 0
(defconstant +cb-words+ 16384)          ; 64 KiB a bank

(defstruct (sm53 (:conc-name sm53-))
  (r (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (256)))
  (p8 (make-array 8 :element-type '(unsigned-byte 1) :initial-element 0)
   :type (simple-array (unsigned-byte 1) (8)))
  ;; CC: bit 0 zero, 1 sign, 2 carry, 3 overflow (the translator's cc_z cc_s cc_c cc_o)
  (cc 0 :type (unsigned-byte 4))
  (cb (make-array (* 32 16384) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (524288)))
  (pc 0 :type (unsigned-byte 64))
  (npc 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8)))

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)

;;; registers: (gpr n) reads R[n], RZ reads 0 because a write never reaches it
(defmacro gpr (n) `(aref (sm53-r cpu) ,n))
(defmacro set-gpr (n v) `(unless (= ,n 255) (setf (gpr ,n) ,v)))

;;; predicates: PT (7) reads true
(defmacro pred (n) `(if (= ,n 7) 1 (aref (sm53-p8 cpu) ,n)))
(defmacro set-pred (n v) `(unless (= ,n 7) (setf (aref (sm53-p8 cpu) ,n) ,v)))

;;; the condition code
(defmacro cc-z () `(bit-at (sm53-cc cpu) 0))
(defmacro cc-c () `(bit-at (sm53-cc cpu) 2))
(defmacro set-cc (z s c o)
  `(setf (sm53-cc cpu) (logior ,z (ash ,s 1) (ash ,c 2) (ash ,o 3))))
;; Z and S of a logic result; C and O keep their values (registers.c shader_flags_logic_extended)
(defmacro set-cc-zs (z s)
  `(setf (sm53-cc cpu) (logior ,z (ash ,s 1) (logand (sm53-cc cpu) 12))))

;;; c[bank][offset]: the word at a byte offset (its low 2 bits ignored)
(defmacro cbuf (bank offset)
  `(aref (sm53-cb cpu) (+ (* ,bank +cb-words+) (wrap 14 (ash ,offset -2)))))

;;; global memory, little-endian
(defmacro gl-load (n a) `(bswap ,n (mem-read ,n ,a)))
(defmacro gl-store (n a v) `(mem-write ,n ,a (bswap ,n (wrap ,n ,v))))

;;; the second operand of the _R, _C and _I forms (emit_int.c shader_integer_right):
;;; register b at 20; c[34..38][20..33 * 4]; a 19-bit immediate at 20, its sign at 56
(defmacro b-reg () `(gpr rb))
(defmacro b-cbuf () `(cbuf cbb (* cbo 4)))
(defmacro b-imm () `(wrap 32 (sext 20 (logior (ash ineg 19) imm19))))

;;; control flow
(defmacro branch-to (target) `(setf (sm53-npc cpu) (wrap 64 ,target)))
