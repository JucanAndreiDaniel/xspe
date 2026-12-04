;;;; hosts.lisp - the code cache, as host interfaces.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Recompiled code lives in an executable region the platform provides
;;;; (unix resolute: one memory mapped twice, read-execute where code runs and
;;;; read-write where it is written, so no page is writable and executable at
;;;; once, and a block being written never stops another thread's code).
;;;;
;;;;   (host-mem-base)              the host address of guest memory's offset
;;;;                                0 (32 bits: an IA-32 host's, which a block
;;;;                                adds to an offset; 0 in a Lisp)
;;;;   (host-code-reset)            forget every block
;;;;   (host-code-used)             the bytes of the region in use
;;;;   (host-code-commit buf len)   copy LEN bytes of BUF into the region ->
;;;;                                their offset (16-byte aligned), or
;;;;                                +code-full+ when the region is full
;;;;
;;;; Running a block, host-code-run, takes the guest's state, so each guest
;;;; declares it (the pair glue, ppcx86.lisp); the C is the same for all (a void *).
;;;;
;;;; Several host threads may run blocks at once (a host mode of the thread
;;;; machinery), so translating is one thread at a time and a block is found
;;;; only once it is whole:
;;;;
;;;;   (host-rec-lock)              take the translation lock -> 1 when it
;;;;                                had to wait for another thread
;;;;   (host-rec-unlock)            let it go
;;;;   (host-rec-tag tags i)        TAGS's element I, read before anything
;;;;                                the store that made it published
;;;;   (host-rec-tag-set tags i v)  TAGS's element I made V after every
;;;;                                write before it (the block's other
;;;;                                fields): a reader that sees V sees them
;;;;   (host-rec-count-add k n)     add N to counter K of this host thread
;;;;   (host-rec-count k)           counter K summed over every host thread
;;;;                                (exact once they stopped)

(in-package :rec)

;; address space: a page costs memory only once code is written to it, and a
;; game's blocks pass 64 MiB
(defconstant +code-size+ (* 256 1024 1024))
(defconstant +code-full+ #xFFFFFFFF)
(defconstant +code-block-max+ 16384)

(defvar *ref-code-used* 0 "reference only: bytes of the region in use")

(defhost host-code-reset () nil
  (setq *ref-code-used* 0)
  nil)

(defhost host-code-used () u32
  *ref-code-used*)

(defhost host-code-commit ((buf (simple-array (unsigned-byte 8) (16384))) (len u32)) u32
  (declare (ignore buf))
  (let ((at *ref-code-used*))
    (if (> (+ at len) +code-size+)
        +code-full+
        (progn (setq *ref-code-used* (* 16 (ceiling (+ at len) 16)))
               at))))

(defhost host-mem-base () u32
  0)

;; the reference has one thread: the lock never waits, a tag is an element
(defhost host-rec-lock () u8
  0)

(defhost host-rec-unlock () nil
  nil)

(defmacro define-rec-tag-hosts ()
  "a tag of block.lisp's table, which has the host's size (rec-slot-bits)"
  (let ((n (ash 1 (rec-slot-bits))))
    `(progn
       (defhost host-rec-tag ((tags (simple-array u64 (,n))) (i u32)) u64
         (aref tags i))
       (defhost host-rec-tag-set ((tags (simple-array u64 (,n))) (i u32) (v u64)) nil
         (setf (aref tags i) v)
         nil))))

(define-rec-tag-hosts)

(defconstant +rec-counts+ 16 "counters host-rec-count-add keeps (the unix resolute's REC_COUNTS)")

(defvar *ref-counts* (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
  "reference only: the counters")

(defhost host-rec-count-add ((k u32) (n u64)) nil
  (setf (aref *ref-counts* k) (wrap 64 (+ (aref *ref-counts* k) n)))
  nil)

(defhost host-rec-count ((k u32)) u64
  (aref *ref-counts* k))

;;; ---- links between blocks ----------------------------------------------------------------
;;; A guest whose blocks link (define-rec-guest :chain t) gives each block a cell its normal exit
;;; jumps through: when the cell names a block, the guest's pc is that block's and the budget left
;;; covers it, the exit goes straight to the block's entry instead of returning. The run loop fills
;;; the cell of the exit a run returned from with the block at the pc it left (block.lisp).
;;;
;;;   The chain record is each host thread's own: the instructions run so far
;;;   (u32 at 0), the budget left (u32 at 4), the cell the run returned from (u64
;;;   at 8, 0 for an early exit), of the instructions run those run natively (u32
;;;   at 16). host-code-run-chain passes its address to the block as a third
;;;   argument, which the block keeps in its frame (emit.lisp) and hands on to
;;;   the block it goes on to.
;;;   (host-code-link-at cell)      the address of cell CELL: the entry (u64 at 0, 0 for
;;;                                 none), the guest pc (u64 at 8), the instructions (u32 at 16)
;;;   (host-code-link cell entry pc len)
;;;                                 cell CELL names the block at ENTRY (+code-full+: none)
;;;   (host-code-run-chain entry cpu left)
;;;                                 run the block at ENTRY and those its exits link to, within
;;;                                 LEFT instructions -> those run (the guest's glue declares
;;;                                 it, as host-code-run)
;;;   (host-code-last-cell)         the cell the last run returned from, +code-full+ when it
;;;                                 left early
;;;   (host-code-chain-native)      of the instructions the last run ran, those run natively
;;;   (host-rec-pending-set cell pc gen)
;;;                                 this host thread's exit to fill: the cell the last run returned
;;;                                 from, the pc it left, block.lisp's generation then
;;;   (host-rec-pending-cell) (host-rec-pending-pc) (host-rec-pending-gen)
;;;
;;; A cell is filled with its entry stored last: the exit reads the entry first, and a thread that
;;; reads it reads the guest pc and length stored before it. An exit whose next pc varies (a blr, a
;;; bctr) has its cell filled again for each new pc while one host thread runs blocks; once several
;;; do, a filled cell keeps its block until it is emptied, or one thread could read another's new pc
;;; with the old entry and run the wrong block.

(defconstant +code-links+ (ash 1 20))

(declaim (type (simple-array u32 (1048576)) *ref-link-entry* *ref-link-len*)
         (type (simple-array u64 (1048576)) *ref-link-pc*)
         (type u32 *ref-chain-total* *ref-chain-left* *ref-chain-last* *ref-chain-native*))
(defparameter *ref-link-entry* (make-array 1048576 :element-type '(unsigned-byte 32) :initial-element 0)
  "reference only: each cell's entry + 1, 0 for none")
(defparameter *ref-link-pc* (make-array 1048576 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *ref-link-len* (make-array 1048576 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ref-chain-total* 0)
(defparameter *ref-chain-left* 0)
(defparameter *ref-chain-last* +code-full+)
(defparameter *ref-chain-native* 0)
(declaim (type u32 *ref-pending-cell* *ref-pending-gen*) (type u64 *ref-pending-pc*))
(defparameter *ref-pending-cell* +code-full+)
(defparameter *ref-pending-pc* 0)
(defparameter *ref-pending-gen* 0)

(defhost host-rec-pending-set ((cell u32) (pc u64) (gen u32)) nil
  (setq *ref-pending-cell* cell *ref-pending-pc* pc *ref-pending-gen* gen)
  nil)

(defhost host-rec-pending-cell () u32
  *ref-pending-cell*)

(defhost host-rec-pending-pc () u64
  *ref-pending-pc*)

(defhost host-rec-pending-gen () u32
  *ref-pending-gen*)

(defhost host-code-link-at ((cell u32)) u64
  (declare (ignore cell))
  0)

(defhost host-code-link ((cell u32) (entry u32) (pc u64) (len u32)) nil
  (setf (aref *ref-link-entry* cell) (if (= entry +code-full+) 0 (wrap 32 (+ entry 1)))
        (aref *ref-link-pc* cell) pc (aref *ref-link-len* cell) len)
  nil)

(defhost host-code-last-cell () u32
  *ref-chain-last*)

(defhost host-code-chain-native () u32
  *ref-chain-native*)
