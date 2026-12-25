;; SPDX-License-Identifier: GPL-3.0-or-later
;; TAGBODY backedge jumping to top while lock is held (and released only after exit label) is refused (#5210)
(in-package :core)
(defhost host-lk-take () nil nil)
(defhost host-lk-drop () nil nil)
(defhost host-blk-read ((n (unsigned-byte 32))) (unsigned-byte 32) n)
(host-does :file host-blk-read)
(deflock lk :take host-lk-take :release host-lk-drop :never (:file))
(define-entry main "main" ()
  (let ((i 0))
    (declare (type (unsigned-byte 32) i))
    (tagbody
      top
        (host-write-udec (host-blk-read i))
        (host-lk-take)
        (setq i (+ i 1))
        (if (< i 2) (go top))
      exit
        (host-lk-drop)))
  (host-newline))
