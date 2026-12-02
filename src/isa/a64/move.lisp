;;;; move.lisp - A64 wide moves, bitfields and extracts, written by hand from the stubs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As int.lisp: the Sail of gen/stubs.lisp (a64.sail) in the normalized
;;;; vocabulary, DEFA64W the two widths of a body.

(in-package :isa.a64)

;;; ---- MOVZ, MOVN, MOVK ([a64.sail] execute_..._insert_movewide) --------------------
;; imm16 at hw * 16 in zeros (MOVZ), its complement (MOVN), or in Rd's old
;; value (MOVK); hw 2 and 3 are undefined in the 32-bit form; Rd 31 the
;; zero register
(defmacro movewide (w kind)
  `(if ,(if (= w 32) `(= (bit-at hw 1) 1) nil)
       (raise :illegal)
       (let* ((pos (* 16 hw))
              (r ,(if (eq kind :k) `(dpb imm16 (byte 16 pos) (xreg rd ,w)) `(ash imm16 pos))))
         (set-x rd ,w ,(if (eq kind :n) `(wrap ,w (lognot r)) 'r)))))

(defa64w movz (w) (movewide w :z))
(defa64w movn (w) (movewide w :n))
(defa64w movk (w) (movewide w :k))
