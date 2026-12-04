;;;; block.lisp - translating blocks, and the block table.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A guest declared with define-rec-guest (guest.lisp: the PS3's PPU and
;;;; SPU) has a translator of its own, which writes a block and commits it
;;;; here (rec-commit-block); its lookup probes this table. A guest that gives
;;;; the hooks below instead (its pair glue: a32x86.lisp, mipsi386.lisp) goes
;;;; through rec-lookup-key and rec-translate-key:
;;;; (rec-fetch addr) its instruction word at ADDR, (rec-insn-bytes insn) its
;;;; length, (rec-count-one insn) and (rec-emit-one at i insn) the first and
;;;; second pass of one instruction (its emitters, gen.lisp, or an
;;;; interpreter call: rec-emit-one -> true when native),
;;;; (rec-ends-block-p insn), (rec-hook-p insn) (an instruction its run loop
;;;; dispatches itself, which only starts a block), (rec-outside-p insn) (an
;;;; instruction no block holds: its run loop always steps it; a MIPS
;;;; branch, whose delay slot follows), (rec-block-begin key)
;;;; (the mode a block is translated in: a block is keyed by its address and
;;;; that key, which holds the address), (rec-insn-done insn fallback) (after
;;;; each instruction of a pass: its static state follows),
;;;; (rec-block-end-sync at) (the state made exact before the block's end,
;;;; AT the address after it), (rec-block-end-pc at) (true when it wrote the
;;;; guest's pc for the block's end itself: after a branch whose delay slot
;;;; the block holds), (rec-delay-branch-p at insn) (a branch at AT that a
;;;; block holds with its delay slot, the next instruction, which must be
;;;; neither outside nor such a branch: the two end the block),
;;;; and the hooks emit.lisp lists.
;;;;
;;;; A block is the straight run of guest instructions from its address up
;;;; to the first that may change the flow of control (rec-ends-block-p), at
;;;; most +rec-max-insns+. Its translation takes two passes: one counts the
;;;; guest GPRs the native instructions use and gives the most used ones the
;;;; alias registers, the other writes the code. Blocks are kept in a
;;;; hash table keyed by guest address and mode (rec-block-begin's key;
;;;; open addressing, linear probing): a block stays found as long as its
;;;; code is in the region, so it is translated once until the region or the
;;;; table is full, when everything is dropped. Guest code is assumed not to change once run (no invalidation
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
;; a table indexed by address bits cannot keep apart. The slot count is the
;; host's (the register map's :slot-bits): 2^20 slots take 21 MiB, which a
;; 16 MiB i486 does not have.
(defconstant +rec-slot-bits+ (rec-slot-bits))
(defconstant +rec-slots+ (ash 1 +rec-slot-bits+))
;; at most half full, where a hit takes 1.5 probes on average; a full table
;; drops every block, as a full region does
(defconstant +rec-held-max+ (ash +rec-slots+ -1))

(defmacro define-rec-table ()
  "the block table's arrays, of +rec-slots+ elements"
  (let ((n (ash 1 (rec-slot-bits))))
    `(progn
       (declaim (type (simple-array u64 (,n)) *rec-tag* *rec-mask*)
                (type (simple-array u32 (,n)) *rec-entry*)
                (type (simple-array u8 (,n)) *rec-len*))
       (defparameter *rec-tag* (make-array ,n :element-type '(unsigned-byte 64) :initial-element 0)
         "the key (the guest address, and its mode) + 1 of the block in each slot (0: none)")
       (defparameter *rec-entry* (make-array ,n :element-type '(unsigned-byte 32) :initial-element 0)
         "the block's entry, an offset in the code region")
       (defparameter *rec-len* (make-array ,n :element-type '(unsigned-byte 8) :initial-element 0)
         "the block's guest instructions")
       (defparameter *rec-mask* (make-array ,n :element-type '(unsigned-byte 64) :initial-element 0)
         "which of the block's guest instructions are native (bit i: the i-th)"))))

(define-rec-table)
(declaim (type u32 *rec-held*)
         (type u64 *rec-blocks* *rec-native* *rec-fallback* *rec-entered* *rec-ran* *rec-ran-native*
               *rec-resets* *rec-lock-waits* *rec-generation*))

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
;; a guest through block.lisp's hooks (one host thread) counts its runs in these; a define-rec-guest
;; guest's are each host thread's own (host-rec-count-add)
(defparameter *rec-entered* 0 "blocks run")
(defparameter *rec-ran* 0 "guest instructions run by blocks")
(defparameter *rec-ran-native* 0 "of those, natively")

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

;; why the region was emptied, the numbers at the last time of each cause (the run's summary)
(declaim (type u32 *rec-region-limit* *rec-reset-used* *rec-reset-held*)
         (type u64 *rec-resets-region* *rec-resets-table* *rec-resets-local*))
(defparameter *rec-region-limit* +code-size+
  "bytes of the code region the blocks may take: a reset comes when the next block would pass them (one
   block always goes in after a reset, whatever the limit)")
(defparameter *rec-resets-region* 0 "resets because a block did not fit in the region")
(defparameter *rec-resets-table* 0 "resets because the table was half full")
(defparameter *rec-resets-local* 0 "resets because a local code table was full (lcode.lisp)")
(defparameter *rec-reset-used* 0 "the region's bytes in use at the last reset for the region")
(defparameter *rec-reset-held* 0 "the table's blocks at the last reset for the table")

;; the system's thread machinery stops every other host thread that runs
;; blocks while the region is reset (its stop-the-world: the system's glue
;; gives it); with none, one thread runs blocks
(declaim (notinline rec-stop-world rec-resume-world))
(defun rec-stop-world () nil)
(defun rec-resume-world () nil)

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

(defun rec-drop (key)
  "forget the block of KEY, if there is one: its slot becomes a tombstone
   (tag 1, the key 0's, which no guest block has), which a probe passes
   over, so the blocks after it in their probe sequence stay found"
  (declare (type u64 key))
  (let ((slot (rec-slot key)))
    (when (= (aref *rec-tag* slot) (wrap 64 (+ key 1)))
      (setf (aref *rec-tag* slot) 1)))
  nil)

(defun rec-slot (key)
  "the slot of the block of KEY (its guest address, and its mode:
   rec-block-begin), or the empty slot it would take: probing from a
   multiplicative hash of the key from bit (rec-slot-shift) on (the
   instructions' alignment), so that code at any stride spreads over the
   table"
  (declare (type u64 key))
  (let ((s (ash (wrap 64 (* (ash key (- (rec-slot-shift))) #x9E3779B97F4A7C15)) (- +rec-slot-bits+ 64)))
        (tag (wrap 64 (+ key 1))))
    (declare (type u32 s))
    (loop
      (let ((at (host-rec-tag *rec-tag* s)))
        (when (or (= at tag) (= at 0)) (return s)))
      (setq s (logand (+ s 1) (- +rec-slots+ 1))))))

(defun rec-new-cell ()
  "a link cell for the block being written, emptied"
  (let ((c (logand *rec-cells* (- +code-links+ 1))))
    (setq *rec-cells* (+ *rec-cells* 1))
    (host-code-link c +code-full+ 0 0)
    c))

(defun rec-full-cause (len local)
  "why a block of LEN bytes cannot go in now: 0 it can, 1 the region, 2 the
   table, 3 the local code table (LOCAL 1: it is full)"
  (declare (type u32 len) (type u8 local))
  (cond ((> (+ (host-code-used) len) *rec-region-limit*) 1)
        ((>= *rec-held* +rec-held-max+) 2)
        ((= local 1) 3)
        (t 0)))

(defun rec-reset-for (cause)
  "every block dropped for CAUSE (rec-full-cause), counted with its numbers"
  (declare (type u8 cause))
  (cond ((= cause 1) (setq *rec-resets-region* (+ *rec-resets-region* 1) *rec-reset-used* (host-code-used)))
        ((= cause 2) (setq *rec-resets-table* (+ *rec-resets-table* 1) *rec-reset-held* *rec-held*))
        (t (setq *rec-resets-local* (+ *rec-resets-local* 1))))
  (setq *rec-resets* (+ *rec-resets* 1))
  (rec-reset))

(defun rec-make-room (len local)
  "room for a block of LEN bytes (the translation lock held), LOCAL as
   rec-full-cause's: when there is none, every block is dropped. With other
   host threads running blocks, it lets the lock go while they all stop (a
   thread waiting for it runs on to its stop), takes it again, and drops
   them only if the room is still missing (another thread's reset may have
   made it) -> bit 0: they were dropped; bit 1: the others wait for
   rec-resume-world after the caller's commit"
  (declare (type u32 len) (type u8 local))
  (if (= (rec-full-cause len local) 0)
      0
      (let ((alone (<= (host-rec-runners) 1)))
        (unless alone
          (host-rec-unlock)
          (rec-stop-world)
          (rec-lock))
        (let ((c (rec-full-cause len local)))
          (unless (= c 0) (rec-reset-for c))
          (logior (if (= c 0) 0 1) (if alone 0 2))))))

(defun rec-commit-block (key n entry mask &optional (cell 0))
  "the block just written in *rec-code* (*rec-pos* bytes, ENTRY its entry
   in them) for the N guest instructions of KEY (its address, and its mode:
   rec-block-begin), MASK its native ones, CELL its link cell (0, a guest
   through block.lisp's hooks: none): copied to the region and put in the
   table, its tag last -> its slot. A full region or table drops every
   block first (rec-make-room; the translation lock held)"
  (declare (type u64 key mask) (type u32 n entry cell))
  (let* ((room (rec-make-room *rec-pos* 0)) (at (host-code-commit *rec-code* *rec-pos*)))
    (declare (type u8 room) (type u32 at))
    ;; the block keeps its cell: the next ones are given out after it
    (when (logtest room 1) (setq *rec-cells* (+ cell 1)))
    ;; the slot after the reset, if any: the probe starts again in an empty table
    (let ((slot (rec-slot key)))
      (setf (aref *rec-entry* slot) (+ at entry)
            (aref *rec-len* slot) n
            (aref *rec-mask* slot) mask
            (aref *rec-cell* slot) cell)
      (host-rec-tag-set *rec-tag* slot (wrap 64 (+ key 1)))
      (setq *rec-held* (+ *rec-held* 1) *rec-blocks* (+ *rec-blocks* 1))
      (when (logtest room 2) (rec-resume-world))
      slot)))

(defun rec-translate-key (pc key)
  "translate the block at guest address PC, in the guest's mode KEY (its
   instruction set, its static state: rec-block-begin) -> its slot"
  (declare (type u64 pc key))
  (let ((n 0) (end nil) (at pc))
    (declare (type u32 n) (type u64 at))
    ;; pass 1: the block's extent and its register uses
    (dotimes (g (rec-ngprs)) (setf (aref *rec-uses* g) 0))
    (setq *rec-temps-max* 0)
    (rec-block-begin key)
    (loop
      (when (or end (>= n +rec-max-insns+)) (return))
      (let ((insn (rec-fetch at)))
        (cond
          ;; a branch with a delay slot the block holds: it and its slot end the block
          ((and (rec-delay-branch-p at insn) (<= (+ n 2) +rec-max-insns+)
                (let* ((sa (wrap 64 (+ at (rec-insn-bytes insn)))) (slot (rec-fetch sa)))
                  (not (or (rec-outside-p slot) (rec-hook-p slot) (rec-delay-branch-p sa slot)))))
           (dotimes (k 2)
             (let ((w (rec-fetch at)))
               (setq *rec-insn-pc* at)
               (rec-count-one w)
               (rec-insn-done w 0)
               (setq at (wrap 64 (+ at (rec-insn-bytes w))) n (+ n 1))))
           (setq end t))
          ((or (and (> n 0) (rec-hook-p insn)) (rec-outside-p insn))
           (setq end t))                ; a hook starts its own block; no block holds an outside one
          (t
           (setq *rec-insn-pc* at)
           (rec-count-one insn)
           (setq end (rec-ends-block-p insn))
           (rec-insn-done insn 0)
           (setq at (wrap 64 (+ at (rec-insn-bytes insn))) n (+ n 1))))))
    (rec-choose-hot)
    ;; pass 2: the code
    (rec-block-begin key)
    (let ((entry (rec-emit-prologue)) (mask 0))
      (declare (type u64 mask))
      (setq at pc)
      (dotimes (i n)
        (let ((insn (rec-fetch at)))
          (rec-begin-insn)
          (setq *rec-insn-pc* at *rec-insn-index* i)
          (if (rec-emit-one at i insn)
              (progn (setq *rec-native* (+ *rec-native* 1) mask (logior mask (ash 1 i)))
                     (rec-insn-done insn 0))
              (progn (setq *rec-fallback* (+ *rec-fallback* 1))
                     (rec-insn-done insn 1)))
          (setq at (wrap 64 (+ at (rec-insn-bytes insn))))))
      (rec-block-end-sync at)
      (rec-emit-end at n (rec-block-end-pc at))
      (rec-commit-block key n entry mask))))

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

(defun rec-lookup-key (pc key)
  "the slot of the block at PC in the guest's mode KEY, translated if need be"
  (declare (type u64 pc key))
  (let ((slot (rec-slot key)))
    (if (= (aref *rec-tag* slot) (wrap 64 (+ key 1)))
        slot
        (rec-translate-key pc key))))

(defun rec-lookup (pc)
  "the slot of the block at PC (a guest of one mode through the hooks: the
   key is the address; a define-rec-guest guest named rec makes its own)"
  (declare (type u64 pc))
  (rec-lookup-key pc pc))

