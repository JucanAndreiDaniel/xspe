;;;; state.lisp - the state of one SM86 lane and of its warp, in the normalized vocabulary (docs/norm.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An Ampere shader (the Switch 2's GPU) runs in warps of +WARP+ (32)
;;;; lanes, as SM53's (src/isa/sm53/state.lisp). The ISA's state (SM86, what
;;;; every semantics body sees as CPU) is one lane: R0-R254 and RZ (255),
;;;; P0-P6 and PT (7), its local memory and the pc. SM86 has no condition
;;;; code: carries are predicates (IADD3's p and q). Instruction words are
;;;; 128 bits; the scheduling bits (105-125: stall, yield, the barriers,
;;;; wait, reuse) change nothing a body computes.
;;;;
;;;; What the warp shares is global state, as SM53's constant buffers: the
;;;; uniform registers UR0-UR62 and URZ (63) and the uniform predicates
;;;; UP0-UP6 and UPT (7) (*SM86-UR*, *SM86-UP*: a register file DEFREGS
;;;; reaches through the slot macros SM86-UR and SM86-UP, which take the
;;;; lane and give the warp's array: a candidate, README.md), the constant
;;;; buffers and the block's shared memory.
;;;;
;;;; Where the warp width is used (for the transpiler): +WARP+ sizes the
;;;; warp's lane array; SM86-WARP-STEP (exec.lisp) runs a body once for each
;;;; active lane, so a body is one lane's semantics. The warp instructions
;;;; (SHFL, VOTE, MATCH, REDUX, BAR) are the only ones that read other lanes.
;;;;
;;;; No body is written yet: gen/stubs.lisp has each form's Sail.

(in-package :isa.sm86)

(defisa sm86 :width 128 :endian :little :state sm86
  :doc "NVIDIA Ampere (SM86) shaders: scaffolds from ScarletNX's Sail, docs/a64-from-sail.md")

(defconstant +warp+ 32)
(defconstant +cb-words+ 16384)          ; 64 KiB a bank, 32 banks (the bank field is 5 bits)
(defconstant +shared-words+ 25600)      ; 100 KiB
(defconstant +local-words+ 4096)        ; 16 KiB a lane

;;; one lane
(defstruct (sm86 (:conc-name sm86-))
  (r (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (256)))
  (p8 (make-array 8 :element-type '(unsigned-byte 1) :initial-element 0)
   :type (simple-array (unsigned-byte 1) (8)))
  (local (make-array 4096 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4096)))
  (lane 0 :type (unsigned-byte 5))
  (pc 0 :type (unsigned-byte 64))
  (npc 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8)))

;;; the warp
(defstruct (sm86-warp (:conc-name sm86-warp-))
  (lanes (let ((v (make-array 32)))
           (dotimes (i 32 v) (setf (aref v i) (make-sm86 :lane i))))
   :type (simple-array sm86 (32)))
  (mask #xFFFFFFFF :type (unsigned-byte 32))
  (pc 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8)))

;;; what the lanes share
(declaim (type (simple-array (unsigned-byte 32) (64)) *sm86-ur*)
         (type (simple-array (unsigned-byte 1) (8)) *sm86-up*)
         (type (simple-array (unsigned-byte 32) (524288)) *sm86-cb*)
         (type (simple-array (unsigned-byte 32) (25600)) *sm86-shared*))
(defvar *sm86-ur* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defvar *sm86-up* (make-array 8 :element-type '(unsigned-byte 1) :initial-element 0))
(defvar *sm86-cb* (make-array (* 32 16384) :element-type '(unsigned-byte 32) :initial-element 0))
(defvar *sm86-shared* (make-array 25600 :element-type '(unsigned-byte 32) :initial-element 0))
;; the slots of the uniform files: the warp's arrays, whichever lane runs
(defmacro sm86-ur (cpu) (declare (ignore cpu)) '*sm86-ur*)
(defmacro sm86-up (cpu) (declare (ignore cpu)) '*sm86-up*)

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)

;;; the register files (docs/norm.md, topic 1): RZ and URZ are zero
;;; registers; PT and UPT read true, which PRED and UPRED test
(defregs sm86
  (gpr :count 256 :width 32 :zero 255 :role :gpr :slot sm86-r)
  (pr :count 8 :width 1 :slot sm86-p8)
  (ugpr :count 64 :width 32 :zero 63 :slot sm86-ur)
  (upr :count 8 :width 1 :slot sm86-up))

(defexceptions sm86 :place (sm86-exc cpu) :kinds ((:illegal +exc-illegal+)))

;; a branch's target counts from the next instruction (sm86_decode.c
;; sm86_branch_target: the offset in units of 4 bytes from it)
(defcontrol sm86 :pc (sm86-pc cpu) :npc (sm86-npc cpu) :addr-width 64 :insn-bytes 16 :rel-base :next)

(defmem sm86 :order :le :addr-width 64)

;;; predicates: PT and UPT (7) read true and drop writes
(defmacro pred (n) `(if (= ,n 7) 1 (reg pr ,n)))
(defmacro set-pred (n v) `(unless (= ,n 7) (set-reg pr ,n ,v)))
(defmacro upred (n) `(if (= ,n 7) 1 (reg upr ,n)))
(defmacro set-upred (n v) `(unless (= ,n 7) (set-reg upr ,n ,v)))

;;; c[bank][offset]: the word at a byte offset (its low 2 bits ignored)
(defmacro cbuf (bank offset)
  `(aref *sm86-cb* (+ (* ,bank +cb-words+) (wrap 14 (ash ,offset -2)))))
