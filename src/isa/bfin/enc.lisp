;;;; enc.lisp - Blackfin run-time encoders made from DEFBFIN16/DEFBFIN32 records, and emitters.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.bfin)

(define-isa-encoders ((bfin16 :type (unsigned-byte 16)) (bfin32 :type (unsigned-byte 32))) :prefix "BFIN-ENC/" :name-fn bfin-encoder-name)

(define-isa-emit bfin-emit16 :width 16 :endian :little)

(defun bfin-emit32 (code pos w32)
  "Write 32-bit Blackfin instruction W32 (iw0 in high 16, iw1 in low 16) at POS; -> POS + 4."
  (declare (type (simple-array (unsigned-byte 8) (16384)) code)
           (type (unsigned-byte 32) pos w32))
  (let ((iw0 (ldb (byte 16 16) w32))
        (iw1 (ldb (byte 16 0) w32)))
    (bfin-emit16 code (bfin-emit16 code pos iw0) iw1)))
