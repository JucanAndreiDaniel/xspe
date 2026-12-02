;;;; hosts.lisp - the code cache, as host interfaces.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Recompiled code lives in an executable region the platform provides
;;;; (unix resolute: mmapped, written while read-write and then made
;;;; read-execute, so no page is writable and executable at once).
;;;;
;;;;   (host-code-reset)            forget every block
;;;;   (host-code-commit buf len)   copy LEN bytes of BUF into the region ->
;;;;                                their offset (16-byte aligned), or
;;;;                                +code-full+ when the region is full
;;;;
;;;; Running a block, host-code-run, takes the guest's state, so each guest
;;;; declares it (the pair glue, ppcx86.lisp); the C is the same for all (a void *).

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
