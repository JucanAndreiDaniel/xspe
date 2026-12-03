;;;; iop.lisp - tests of the IOP's HLE at the SIF level: FILEIO's answers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The RPC servers of src/sys/ps2/iop.lisp called as a SIF call would call
;;;; them, their arguments and answers in EE RAM: FILEIO's initialisation
;;;; answers its version as text (Play!'s Iop_FileIo.cpp).

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun ram-text (a n)
  (coerce (loop for i below n collect (code-char (ram-read8 (+ a i)))) 'string))

(defun ram-fill (a n v) (dotimes (i n) (ram-write8 (+ a i) v)))

(defconstant +args+ #x20000)
(defconstant +ret+ #x10000)

(defun fileio-init (size)
  "FILEIO's initialisation with a SIZE-byte answer -> the answer's 8 bytes as text (the rest left #x2A)"
  (ram-fill +ret+ 8 42)
  (ram-fill +args+ 16 0)
  (check "the initialisation is answered" (iop-fileio #xFF +args+ +ret+ size) 1)
  (ram-text +ret+ 8))

(defun iop-main ()
  (stage-reset)
  (check "init, 8 bytes: the version and four dots" (fileio-init 8) "1000....")
  (check "init, 4 bytes: the version alone" (fileio-init 4) "1000****")
  (setq *iop-fileio-version* 2800)
  (check "init, another version" (fileio-init 8) "2800....")
  (setq *iop-fileio-version* 1000)
  nil)

(iop-main)
