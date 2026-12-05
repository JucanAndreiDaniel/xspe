;;;; alias.lisp - two views of the same pages of the wide space: the hle mode's map of a shared memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host interfaces with which the kernel maps a shared memory in the
;;;; hle mode (kernel/shmem.lisp, the shm-alias switch). Each argument is on
;;;; a page, and the two ranges do not overlap.
;;;;
;;;;   * (host-wmem-alias to from size): the SIZE bytes at TO are the pages
;;;;     at FROM from now on: a write at either shows at both. What was at
;;;;     TO goes. FROM has one alias at a time, and at most 16 ranges are
;;;;     FROM of an alias in a run (the unix resolute's table,
;;;;     CTIL_WMEM_ALIASES: one more stops the run, with a message). The
;;;;     kernel's are its SHM-MAX backing blocks.
;;;;   * (host-wmem-unalias to size): the SIZE bytes at TO are pages of their
;;;;     own again, zeroed. FROM keeps its bytes.
;;;;
;;;; The reference (here) shares the page vectors of core's
;;;; *GUEST-WIDE-MEMORY*. The unix resolute maps one memory with no file
;;;; behind it at both places; the dos resolute has none (no machine of a
;;;; dos build maps one). They belong to the wide space (src/core/mem.lisp)
;;;; when a second machine needs them.

(in-package :sys.horizon)

(defhost host-wmem-alias ((to (unsigned-byte 64)) (from (unsigned-byte 64)) (size (unsigned-byte 64))) nil
  (dotimes (i (ash size -12))
    (setf (gethash (+ (ash to -12) i) *guest-wide-memory*) (guest-wide-page (+ from (* i 4096)))))
  nil)

(defhost host-wmem-unalias ((to (unsigned-byte 64)) (size (unsigned-byte 64))) nil
  (dotimes (i (ash size -12))
    (remhash (+ (ash to -12) i) *guest-wide-memory*))
  nil)
