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
