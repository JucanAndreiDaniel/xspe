;;;; vec.lisp - 128-bit values in recompiled code: XMM registers and the block's constant pool.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Run-time code (the static subset), beside emit.lisp: what the emitters
;;;; gen.lisp makes call for a plan's 128-bit operands (isel's kind :v128).
;;;;
;;;;   - A block's hot 128-bit guest registers (two uses at least, the most
;;;;     used first) are held in the register map's :vec-alias for the whole
;;;;     block, as hot GPRs are in :gpr-alias: loaded at its entry, read and
;;;;     written in place (rec-vec-in, rec-vec-out, rec-vec-want), and those
;;;;     written stored before the state must be exact: at the block's end
;;;;     and before any call (a fallback, a space's write hook), after which
;;;;     all are loaded again (every XMM register is caller-saved). emit.lisp's
;;;;     rec-choose-hot, rec-load-hot and rec-flush-dirty do both classes.
;;;;   - Another 128-bit guest register is read from the state into an XMM
;;;;     temporary (MOVDQU) and a write stores the result there. The
;;;;     temporaries are the map's :vec-scratch, dead at the end of each
;;;;     guest instruction, as the general scratch registers are.
;;;;   - A static 128-bit value (an immediate splatted over the lanes) is
;;;;     data of the block: rec-vconst-in loads it rip-relative from a pool
;;;;     that rec-pool-flush writes after the block's last instruction, where
;;;;     it also sets each load's displacement. A value used twice is there
;;;;     once.

(in-package :rec)

(defmacro define-vec-tables ()
  (let ((scratch (regmap-numbers :vec-scratch)))
    `(progn
       (defconstant +rec-nvscratch+ ,(length scratch))
       (declaim (type (simple-array u8 (,(length scratch))) *rec-vscratch*))
       (defparameter *rec-vscratch*
         (make-array ,(length scratch) :element-type '(unsigned-byte 8) :initial-contents ',scratch)
         "the XMM temporaries, in the order they are taken"))))

(define-vec-tables)

(defmacro define-vec-context ()
  "the translated guest's 128-bit registers and their aliases, sized for
   every guest of the build and set by a guest's begin (guest.lisp), beside
   emit.lisp's context of its GPRs"
  (let* ((cs (mapcar (lambda (g) (guest-context (car g))) *rec-regmaps*))
         (vregs (max 1 (reduce #'max (mapcar (lambda (x) (getf x :vregs)) cs))))
         (aliases (max 1 (reduce #'max (mapcar (lambda (x) (length (getf x :valiases))) cs)))))
    `(progn
       (declaim (type (simple-array u8 (,vregs)) *rec-valias* *rec-vuses* *rec-vdirty*)
                (type (simple-array u8 (,aliases)) *rec-valias-regs*)
                (type u8 *rec-vregs* *rec-nvalias*))
       (defparameter *rec-valias* (make-array ,vregs :element-type '(unsigned-byte 8) :initial-element 255)
         "128-bit guest register -> its XMM alias in this block, or 255")
       (defparameter *rec-vuses* (make-array ,vregs :element-type '(unsigned-byte 8) :initial-element 0)
         "128-bit guest register -> uses by the block's native instructions")
       (defparameter *rec-vdirty* (make-array ,vregs :element-type '(unsigned-byte 8) :initial-element 0)
         "128-bit guest register -> 1 when its alias holds a value not yet stored")
       (defparameter *rec-valias-regs* (make-array ,aliases :element-type '(unsigned-byte 8) :initial-element 255)
         "the translated guest's XMM alias registers")
       (defparameter *rec-nvalias* 0 "how many it has")
       (defparameter *rec-vregs* 0 "the translated guest's 128-bit registers XMM registers may hold"))))

(define-vec-context)

;; an instruction's share of the pool: a block of +rec-max-insns+ never fills it
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +rec-pool-insn+ 2 "the static 128-bit values one guest instruction's plans may load")
  (defconstant +rec-pool-max+ 128 "the pool's values: +rec-pool-insn+ for each of a block's 64 instructions"))

(declaim (type u32 *rec-vfree* *rec-npool* *rec-nfix* *rec-insn-index*)
         (type (simple-array u64 (256)) *rec-pool*)
         (type (simple-array u32 (256)) *rec-pool-fix*))
(defparameter *rec-vfree* 0 "a bit per XMM temporary (by its index in *rec-vscratch*) that is free")
(defparameter *rec-pool* (make-array 256 :element-type '(unsigned-byte 64) :initial-element 0)
  "the block's 128-bit constants: low half, high half")
(defparameter *rec-npool* 0)
(defparameter *rec-pool-fix* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0)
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
  (when (/= r keep)
    (dotimes (i +rec-nvscratch+)
      (when (= (aref *rec-vscratch* i) r)
        (setq *rec-vfree* (logior *rec-vfree* (ash 1 i))))))
  nil)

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

(defun rec-vcount (g)
  "count a use of 128-bit guest register G (the translator's first pass)"
  (declare (type u8 g))
  (when (and (< g *rec-vregs*) (< (aref *rec-vuses* g) 255))
    (setf (aref *rec-vuses* g) (+ (aref *rec-vuses* g) 1)))
  nil)

(defun rec-choose-vhot ()
  "give the most used 128-bit guest registers (two uses at least) the XMM
   alias registers; the counts start again for the next block"
  (dotimes (g *rec-vregs*) (setf (aref *rec-valias* g) +no-reg+))
  (dotimes (k *rec-nvalias*)
    (let ((best *rec-vregs*) (most 1))
      (dotimes (g *rec-vregs*)
        (when (and (> (aref *rec-vuses* g) most) (= (aref *rec-valias* g) +no-reg+))
          (setq best g most (aref *rec-vuses* g))))
      (when (< best *rec-vregs*)
        (setf (aref *rec-valias* best) (aref *rec-valias-regs* k)))))
  (dotimes (g *rec-vregs*) (setf (aref *rec-vuses* g) 0))
  nil)

(defun rec-vec-reset ()
  "a block starts: no alias holds an unstored value"
  (dotimes (g *rec-vregs*) (setf (aref *rec-vdirty* g) 0))
  nil)

(defun rec-load-vhot ()
  "load every XMM alias from the state: at the block's entry and after a call"
  (dotimes (g *rec-vregs*)
    (when (/= (aref *rec-valias* g) +no-reg+)
      (rec-x86-ctx (x86-form-index 'movdqu.xmm.xmm/m128) (aref *rec-valias* g) (rec-gpr-off g))))
  nil)

(defun rec-flush-vdirty ()
  "store the XMM aliases whose guest register was written"
  (dotimes (g *rec-vregs*)
    (when (= (aref *rec-vdirty* g) 1)
      (rec-vstate-out (rec-gpr-off g) (aref *rec-valias* g))
      (setf (aref *rec-vdirty* g) 0)))
  nil)

(defun rec-vtemp-p (r)
  "is XMM register R one of the temporaries?"
  (declare (type u8 r))
  (let ((is nil))
    (dotimes (i +rec-nvscratch+) (when (= (aref *rec-vscratch* i) r) (setq is t)))
    is))

(defun rec-vec-in (g)
  "an XMM register holding the 128-bit guest register G: its alias, or a
   temporary loaded from the state"
  (declare (type u8 g))
  (if (and (< g *rec-vregs*) (/= (aref *rec-valias* g) +no-reg+))
      (aref *rec-valias* g)
      (rec-vstate-in (rec-gpr-off g))))

(defun rec-vec-want (g)
  "where the result for 128-bit guest register G is best computed: its alias, or +no-reg+"
  (declare (type u8 g))
  (if (< g *rec-vregs*) (aref *rec-valias* g) +no-reg+))

(defun rec-vec-out (g r)
  "the 128-bit guest register G = XMM register R: into its alias, stored
   later (rec-flush-vdirty), or to the state"
  (declare (type u8 g r))
  (if (and (< g *rec-vregs*) (/= (aref *rec-valias* g) +no-reg+))
      (progn (rec-vmov (aref *rec-valias* g) r)
             (setf (aref *rec-vdirty* g) 1))
      (rec-vstate-out (rec-gpr-off g) r))
  nil)

(defun rec-vdest (want rwin o1 o2)
  "the XMM register a form writes its result to, as REC-DEST: WANT, the
   preferred one, when no other input O1, O2 is in it; else RWIN, the input
   the form reads as its destination, when that is a temporary no other
   input is in (an alias keeps its guest register's value); else a new
   temporary. RWIN is copied in first"
  (declare (type u8 want rwin o1 o2))
  (let ((r (cond ((and (/= want +no-reg+)
                       (or (= rwin +no-reg+) (= rwin want) (and (/= o1 want) (/= o2 want))))
                  want)
                 ((and (/= rwin +no-reg+) (rec-vtemp-p rwin) (/= rwin o1) (/= rwin o2)) rwin)
                 (t (rec-vtemp)))))
    (when (/= rwin +no-reg+) (rec-vmov r rwin))
    r))

(defun rec-vconst-in (hi lo)
  "an XMM temporary holding the 128-bit constant HI:LO, loaded from the
   block's pool: MOVDQU xmm, [rip + d], d set by REC-POOL-FLUSH"
  (declare (type u64 hi lo))
  (let ((r (rec-vtemp)) (k 0))
    (declare (type u32 k))
    (loop
      (when (or (>= k *rec-npool*)
                (and (= (aref *rec-pool* (* 2 k)) lo) (= (aref *rec-pool* (+ (* 2 k) 1)) hi)))
        (return))
      (setq k (+ k 1)))
    (when (and (= k *rec-npool*) (< k +rec-pool-max+))
      (setf (aref *rec-pool* (* 2 k)) lo
            (aref *rec-pool* (+ (* 2 k) 1)) hi)
      (setq *rec-npool* (+ *rec-npool* 1)))
    (setq *rec-pos* (x86-emit-mem *rec-code* *rec-pos* (x86-form-index 'movdqu.xmm.xmm/m128) r 16 16 1 0 0 0))
    (when (< *rec-nfix* +rec-pool-max+)
      (setf (aref *rec-pool-fix* (* 2 *rec-nfix*)) (- *rec-pos* 4)
            (aref *rec-pool-fix* (+ (* 2 *rec-nfix*) 1)) k)
      (setq *rec-nfix* (+ *rec-nfix* 1)))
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
