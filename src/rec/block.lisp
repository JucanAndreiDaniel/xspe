;;;; block.lisp - translating blocks, and the block table.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A guest's translator (define-rec-guest, guest.lisp) writes a block and
;;;; commits it here (rec-commit-block); its lookup probes this table.
;;;;
;;;; A block is the straight run of guest instructions from its address up
;;;; to the first that may change the flow of control (rec-ends-block-p), at
;;;; most +rec-max-insns+. Its translation takes two passes: one counts the
;;;; guest GPRs the native instructions use and gives the most used ones the
;;;; alias registers, the other writes the code. Blocks are kept in a
;;;; hash table keyed by guest address (open addressing, linear probing): a
;;;; block stays found as long as its code is in the region, so it is
;;;; translated once until the region or the table is full, when everything is
;;;; dropped. Guest code is assumed not to change once run (no invalidation
;;;; yet; rec-reset drops every block).
;;;;
;;;; Several host threads may run blocks at once (hosts.lisp): a lookup reads
;;;; the table without a lock, and a translation takes the translation lock
;;;; (rec-lock), looks again (another thread may have just made the block)
;;;; and puts the block in with its tag stored last, so a lookup that finds
;;;; the tag finds the block whole. rec-reset reuses the region: it runs only
;;;; while no other thread runs or looks up a block. The run counters are
;;;; each host thread's own, summed when read (rec-entered and the others).
;;;;
;;;; A guest whose blocks link (define-rec-guest :chain t) gives each block a
;;;; cell (hosts.lisp) its normal exit jumps through to the next block; the
;;;; run loop fills it (rec-link-last). A drop empties nothing in place: the
;;;; cells are given out again from 0, each emptied as it is given, and the
;;;; generation tells a run loop that a drop came between a run and its fill.

(in-package :rec)

(defconstant +rec-max-insns+ 64)
;; Every block in the region stays in the table, so each is translated once
;; per region: a game runs hundreds of thousands of block addresses, which
;; a table indexed by address bits cannot keep apart.
(defconstant +rec-slot-bits+ 20)
(defconstant +rec-slots+ (ash 1 +rec-slot-bits+))
;; at most half full, where a hit takes 1.5 probes on average; a full table
;; drops every block, as a full region does
(defconstant +rec-held-max+ (ash +rec-slots+ -1))

(declaim (type (simple-array u64 (1048576)) *rec-tag*)
         (type (simple-array u32 (1048576)) *rec-entry*)
         (type (simple-array u8 (1048576)) *rec-len*)
         (type (simple-array u64 (1048576)) *rec-mask*)
         (type u32 *rec-held*)
         (type u64 *rec-blocks* *rec-native* *rec-fallback* *rec-resets* *rec-lock-waits*))

(defparameter *rec-tag* (make-array 1048576 :element-type '(unsigned-byte 64) :initial-element 0)
  "the guest address + 1 of the block in each slot (0: none)")
(defparameter *rec-entry* (make-array 1048576 :element-type '(unsigned-byte 32) :initial-element 0)
  "the block's entry, an offset in the code region")
(defparameter *rec-len* (make-array 1048576 :element-type '(unsigned-byte 8) :initial-element 0)
  "the block's guest instructions")
(defparameter *rec-mask* (make-array 1048576 :element-type '(unsigned-byte 64) :initial-element 0)
  "which of the block's guest instructions are native (bit i: the i-th)")
(defparameter *rec-held* 0 "blocks in the table")
(declaim (type (simple-array u32 (1048576)) *rec-cell*) (type u32 *rec-cells* *rec-gen*))
(defparameter *rec-cell* (make-array 1048576 :element-type '(unsigned-byte 32) :initial-element 0)
  "the link cell of the block in each slot (a guest whose blocks link)")
(defparameter *rec-cells* 0 "link cells given out since the last drop")
(defparameter *rec-gen* 0 "drops so far")
(defconstant +rec-count-linked+ 9 "runs that went on through a link past their first block (after lcode.lisp's counters)")
(defun rec-linked () (host-rec-count +rec-count-linked+))
(defparameter *rec-resets* 0 "times the region or the table was full and every block was dropped")
(defparameter *rec-blocks* 0 "blocks translated")
(defparameter *rec-native* 0 "guest instructions translated to native code")
(defparameter *rec-fallback* 0 "guest instructions translated to interpreter calls")
(defparameter *rec-lock-waits* 0 "translations that waited for another thread's (rec-lock)")

;; the run counters, each host thread's own (host-rec-count-add)
(defconstant +rec-count-entered+ 0 "blocks run")
(defconstant +rec-count-ran+ 1 "guest instructions run by blocks")
(defconstant +rec-count-ran-native+ 2 "of those, natively")

(defun rec-entered () (host-rec-count +rec-count-entered+))
(defun rec-ran () (host-rec-count +rec-count-ran+))
(defun rec-ran-native () (host-rec-count +rec-count-ran-native+))

(defun rec-lock ()
  "take the translation lock, counting a wait for another thread"
  (when (= (host-rec-lock) 1)
    (setq *rec-lock-waits* (+ *rec-lock-waits* 1)))
  nil)

;; the other tables of blocks in the region (lcode.lisp's) drop theirs with
;; this one's, in the same pause of the other threads
(declaim (notinline rec-reset-others))
(defun rec-reset-others () nil)

(defun rec-reset ()
  "drop every block, of every table in the region (no other thread running
   or looking up one)"
  (dotimes (i +rec-slots+) (setf (aref *rec-tag* i) 0))
  (setq *rec-held* 0 *rec-cells* 0 *rec-gen* (wrap 32 (+ *rec-gen* 1)))
  (host-code-reset)
  (rec-reset-others)
  nil)

(defun rec-slot (pc)
  "the slot of the block at PC, or the empty slot it would take: probing
   from a multiplicative hash of its word address, so that code at any
   stride spreads over the table"
  (declare (type u64 pc))
  (let ((s (ash (wrap 64 (* (ldb (byte 30 2) pc) #x9E3779B97F4A7C15)) (- +rec-slot-bits+ 64)))
        (key (wrap 64 (+ pc 1))))
    (declare (type u32 s))
    (loop
      (let ((tag (host-rec-tag *rec-tag* s)))
        (when (or (= tag key) (= tag 0)) (return s)))
      (setq s (logand (+ s 1) (- +rec-slots+ 1))))))

(defun rec-new-cell ()
  "a link cell for the block being written, emptied"
  (let ((c (logand *rec-cells* (- +code-links+ 1))))
    (setq *rec-cells* (+ *rec-cells* 1))
    (host-code-link c +code-full+ 0 0)
    c))

(defun rec-commit-block (pc n entry mask cell)
  "the block just written in *rec-code* (*rec-pos* bytes, ENTRY its entry
   in them) for the N guest instructions at PC, MASK its native ones, CELL
   its link cell: copied to the region and put in the table, its tag last ->
   its slot. A full region or table drops every block first (the translation
   lock held)"
  (declare (type u64 pc mask) (type u32 n entry cell))
  (let ((at (if (>= *rec-held* +rec-held-max+) +code-full+ (host-code-commit *rec-code* *rec-pos*))))
    (when (= at +code-full+)
      (rec-reset)
      ;; the block keeps its cell: the next ones are given out after it
      (setq *rec-resets* (+ *rec-resets* 1) *rec-cells* (+ cell 1))
      (setq at (host-code-commit *rec-code* *rec-pos*)))
    (let ((slot (rec-slot pc)))
      (setf (aref *rec-entry* slot) (+ at entry)
            (aref *rec-len* slot) n
            (aref *rec-mask* slot) mask
            (aref *rec-cell* slot) cell)
      (host-rec-tag-set *rec-tag* slot (wrap 64 (+ pc 1)))
      (setq *rec-held* (+ *rec-held* 1) *rec-blocks* (+ *rec-blocks* 1))
      slot)))

(defun rec-count-run (slot n)
  "count a run of block SLOT that ran N guest instructions (the first N)"
  (declare (type u32 n))
  (host-rec-count-add +rec-count-entered+ 1)
  (host-rec-count-add +rec-count-ran+ n)
  (host-rec-count-add +rec-count-ran-native+
                      (logcount (if (>= n 64)
                                    (aref *rec-mask* slot)
                                    (logand (aref *rec-mask* slot) (- (ash 1 n) 1)))))
  n)
