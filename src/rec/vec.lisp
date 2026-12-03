;;;; vec.lisp - 128-bit values in recompiled code: XMM registers and the block's constant pool.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Run-time code (the static subset), beside emit.lisp: what the emitters
;;;; gen.lisp makes call for a plan's 128-bit operands (isel's kind :v128).
;;;;
;;;;   - A 128-bit guest register lives in the state; a form reads it into an
;;;;     XMM temporary (rec-vec-in: MOVDQU from the state) and a write stores
;;;;     the result there (rec-vec-out). The temporaries are the register
;;;;     map's :vec-scratch, dead at the end of each guest instruction, as
;;;;     the general scratch registers are; no guest register is kept in an
;;;;     XMM register across instructions yet (the map's :vec-alias).
;;;;   - A static 128-bit value (an immediate splatted over the lanes) is
;;;;     data of the block: rec-vconst-in loads it rip-relative from a pool
;;;;     that rec-pool-flush writes after the block's last instruction, where
;;;;     it also sets each load's displacement. A value used twice is there
;;;;     once.

(in-package :rec)

(defmacro define-vec-tables ()
  ;; a host with no XMM register in its map (IA-32) has no temporary, so no plan with a 128-bit operand fits
  (let ((scratch (mapcar #'host-reg-number (regmap-opt :vec-scratch))))
    `(progn
       (defconstant +rec-nvscratch+ ,(length scratch))
       (declaim (type (simple-array u8 (,(length scratch))) *rec-vscratch*))
       (defparameter *rec-vscratch*
         (make-array ,(length scratch) :element-type '(unsigned-byte 8) :initial-contents ',scratch)
         "the XMM temporaries, in the order they are taken"))))

(define-vec-tables)

;; an instruction's share of the pool: a block of +rec-max-insns+ never fills it
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +rec-pool-insn+ 32 "the static 128-bit values one guest instruction's plans may read (gen.lisp's variant-fits-p)")
  (defconstant +rec-pool-insn-loads+ 96 "the reads of them one guest instruction's code may hold")
  (defconstant +rec-pool-max+ 512 "the pool's values (it keeps a value once): a block ends before an instruction that might pass it")
  (defconstant +rec-pool-loads+ 6144 "the reads of them in a block: +rec-pool-insn-loads+ for each of its 64 instructions"))

(declaim (type u32 *rec-vfree* *rec-npool* *rec-nfix* *rec-insn-index*)
         (type (simple-array u64 (1024)) *rec-pool*)
         (type (simple-array u32 (12288)) *rec-pool-fix*))
(defparameter *rec-vfree* 0 "a bit per XMM temporary (by its index in *rec-vscratch*) that is free")
(defparameter *rec-pool* (make-array 1024 :element-type '(unsigned-byte 64) :initial-element 0)
  "the block's 128-bit constants: low half, high half")
(defparameter *rec-npool* 0)
(defparameter *rec-pool-fix* (make-array 12288 :element-type '(unsigned-byte 32) :initial-element 0)
  "each load of one: where its displacement is in the block, and which constant")
(defparameter *rec-nfix* 0)
(defparameter *rec-insn-index* 0 "which instruction of its block is being translated (the translator sets it)")

(defun rec-vtemp ()
  "an XMM temporary for the current guest instruction: the first free one
   (gen.lisp's variant-fits-p keeps an instruction within them)"
  (let ((i 0))
    (declare (type u8 i))
    (loop (when (or (logbitp i *rec-vfree*) (>= (+ i 1) +rec-nvscratch+)) (return)) (setq i (+ i 1)))
    (setq *rec-vfree* (logand *rec-vfree* (lognot (ash 1 i))))
    (aref *rec-vscratch* i)))

(defun rec-vtemp-free (r keep)
  "XMM register R, read by a form whose result is KEEP, holds nothing now"
  (declare (type u8 r keep))
  (when (and (/= r keep) (not (rec-vpinned-p r)))
    (dotimes (i +rec-nvscratch+)
      (when (= (aref *rec-vscratch* i) r)
        (setq *rec-vfree* (logior *rec-vfree* (ash 1 i))))))
  nil)

(defun rec-vpin (r)
  "as REC-PIN for an XMM register"
  (declare (type u8 r))
  (when (< r 32) (setq *rec-vpinned* (logior *rec-vpinned* (ash 1 r))))
  nil)

(defun rec-vunpin (r)
  (declare (type u8 r))
  (when (< r 32) (setq *rec-vpinned* (logand *rec-vpinned* (lognot (ash 1 r)))))
  nil)

(defun rec-vpinned-p (r)
  (declare (type u8 r))
  (and (< r 32) (logbitp r *rec-vpinned*)))

(defun rec-vmov (dst src)
  (declare (type u8 dst src))
  (unless (= dst src)
    (rec-x86 (x86-form-index 'movdqa.xmm.xmm/m128) dst src 0 0)))

(defun rec-vstate-in (off)
  "an XMM temporary loaded with the 128 bits of the state at OFF"
  (declare (type u32 off))
  (let ((r (rec-vtemp)))
    (rec-x86-ctx (x86-form-index 'movdqu.xmm.xmm/m128) r off)
    r))

(defun rec-vstate-out (off r)
  "the 128 bits of the state at OFF = XMM register R"
  (declare (type u32 off) (type u8 r))
  (rec-x86-ctx (x86-form-index 'movdqu.xmm/m128.xmm) r off)
  nil)

(defun rec-vec-in (g)
  "an XMM temporary holding the 128-bit guest register G"
  (declare (type u8 g))
  (rec-vstate-in (rec-gpr-off g)))

(defun rec-vec-out (g r)
  "the 128-bit guest register G = XMM register R"
  (declare (type u8 g r))
  (rec-vstate-out (rec-gpr-off g) r))

(defun rec-vdest (want rwin o1 o2)
  "the XMM register a form writes its result to, as REC-DEST: RWIN, the
   input the form reads as its destination, copied in first unless it is
   the result itself (every XMM register here is a temporary, so it may
   be, when no other input O1, O2 is in it)"
  (declare (type u8 want rwin o1 o2) (ignore want))
  (let ((r (if (and (/= rwin +no-reg+) (not (rec-vpinned-p rwin)) (/= rwin o1) (/= rwin o2)) rwin (rec-vtemp))))
    (when (/= rwin +no-reg+) (rec-vmov r rwin))
    r))

(defun rec-pool-full ()
  "say that the block's pool is full, with its counts, and stop the run (an
   index past the pool's end: lowered code has no other error)"
  (host-write-string "rec: the block's constant pool is full: ")
  (host-write-udec *rec-npool*) (host-write-string " values of ")
  (host-write-udec +rec-pool-max+) (host-write-string " and ")
  (host-write-udec *rec-nfix*) (host-write-string " reads of ")
  (host-write-udec +rec-pool-loads+) (host-write-string "; an instruction may add ")
  (host-write-udec +rec-pool-insn+) (host-write-string " and ")
  (host-write-udec +rec-pool-insn-loads+)
  (host-newline)
  (setf (aref *rec-pool* (+ (* 2 +rec-pool-max+) *rec-npool*)) 0)
  nil)

(defun rec-pool-read (hi lo)
  "the code's last four bytes are a rip-relative displacement to the
   128-bit constant HI:LO in the block's pool, set by REC-POOL-FLUSH"
  (declare (type u64 hi lo))
  (let ((k 0))
    (declare (type u32 k))
    (loop
      (when (or (>= k *rec-npool*)
                (and (= (aref *rec-pool* (* 2 k)) lo) (= (aref *rec-pool* (+ (* 2 k) 1)) hi)))
        (return))
      (setq k (+ k 1)))
    ;; a full pool is the translator's fault (a block ends before an instruction that
    ;; might not fit): said, and the run stops, rather than a read of a slot never filled
    (when (or (and (= k *rec-npool*) (>= k +rec-pool-max+)) (>= *rec-nfix* +rec-pool-loads+))
      (rec-pool-full))
    (when (= k *rec-npool*)
      (setf (aref *rec-pool* (* 2 k)) lo
            (aref *rec-pool* (+ (* 2 k) 1)) hi)
      (setq *rec-npool* (+ *rec-npool* 1)))
    (setf (aref *rec-pool-fix* (* 2 *rec-nfix*)) (- *rec-pos* 4)
          (aref *rec-pool-fix* (+ (* 2 *rec-nfix*) 1)) k)
    (setq *rec-nfix* (+ *rec-nfix* 1))
    nil))

(defun rec-x86-pool (form reg hi lo vvvv)
  "form FORM (no immediate) with the memory operand the 128-bit constant
   HI:LO in the block's pool, which lies 16-aligned: [rip + d]"
  (declare (type u32 form) (type u8 reg vvvv) (type u64 hi lo))
  (setq *rec-pos* (x86-emit-mem *rec-code* *rec-pos* form reg 16 16 1 0 vvvv 0))
  (rec-pool-read hi lo))

(defun rec-vconst-in (hi lo)
  "an XMM temporary holding the 128-bit constant HI:LO, loaded from the
   block's pool: MOVDQU xmm, [rip + d]"
  (declare (type u64 hi lo))
  (let ((r (rec-vtemp)))
    (rec-x86-pool (x86-form-index 'movdqu.xmm.xmm/m128) r hi lo 0)
    r))

(defun rec-pool-flush ()
  "the block's pool, after its last instruction: each constant's 16 bytes
   (16-aligned in the block), then every load's displacement to its own"
  (when (> *rec-nfix* 0)
    (loop
      (when (= (logand *rec-pos* 15) 0) (return))
      (setf (aref *rec-code* *rec-pos*) #xCC)
      (setq *rec-pos* (+ *rec-pos* 1)))
    (let ((base *rec-pos*))
      (declare (type u32 base))
      (dotimes (k (* 2 *rec-npool*))
        (dotimes (b 8)
          (setf (aref *rec-code* (+ base (* 8 k) b)) (ldb (byte 8 (* 8 b)) (aref *rec-pool* k)))))
      (setq *rec-pos* (+ base (* 16 *rec-npool*)))
      (dotimes (f *rec-nfix*)
        (let* ((at (aref *rec-pool-fix* (* 2 f)))
               (d (wrap 32 (- (+ base (* 16 (aref *rec-pool-fix* (+ (* 2 f) 1)))) (+ at 4)))))
          (declare (type u32 at d))
          (dotimes (b 4)
            (setf (aref *rec-code* (+ at b)) (ldb (byte 8 (* 8 b)) d)))))))
  (setq *rec-npool* 0 *rec-nfix* 0)
  nil)
