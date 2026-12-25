;;;; enc.lisp - the UNIVAC I host role: the run-time encoders, the times, and what is refused.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (univac1-enc/NAME n m) for each instruction -> its 36-bit word, the
;;;; six codes with the first in the high bits (sem.lisp): N the second
;;;; character's code, M the address as three codes (UNIVAC1-ADDR-FIELD).
;;;; A field that the encoding cannot hold gives +ENC-REFUSED+, never a
;;;; masked value. The third character, which the machine ignores, is 0
;;;; ([U1-M54] PDF p9: "Its usual value is 0"). (univac1-emit-pair cpu w left right) stores two words of
;;;; six codes as the word W of memory.
;;;;
;;;; The times: [U1-M53]'s C-10 list (PDF p244 to 251), the average time of
;;;; each instruction in microseconds; a shift is 40.5n + 245, here for n =
;;;; 1. The tape and printer times are the computer's time only.
;;;;
;;;; Refused: tiles (:character-registers). The matcher's tiles are
;;;; instructions that write one register of a value. The UNIVAC I's
;;;; registers are words of 12 characters, and its bodies change them a
;;;; character at a time through word.lisp's functions: symexec gives no
;;;; value of one register. A tile of a word of characters needs a kind
;;;; of value that core's tile vocabulary does not have yet.

(in-package :isa.univac1)

(defconstant +enc-refused+ #xFFFFFFFFFFFF)

(defun univac1-addr-field (a)
  "the three digit codes of address A (0 to 999) as the 18-bit field m; a larger A gives a value that no
   field holds, so that the encoder refuses it"
  (declare (type (unsigned-byte 32) a))
  (if (> a 999)
      (the (unsigned-byte 32) #x40000)
      (the (unsigned-byte 32) (+ (* 4096 (+ 3 (floor a 100))) (* 64 (+ 3 (mod (floor a 10) 10))) (+ 3 (mod a 10))))))

(define-isa-encoders univac1 :prefix "UNIVAC1-ENC/" :name-fn univac1-encoder-name :type (unsigned-byte 32) :result-type (unsigned-byte 64) :refuse +enc-refused+ :extra-bits #.(ash 3 18))

(defun univac1-emit-pair (cpu w left right)
  "the instructions LEFT and RIGHT (36-bit words) as word W; -> 1, or 0 and nothing stored for a refused one"
  (declare (type univac cpu) (type (unsigned-byte 16) w) (type (unsigned-byte 64) left right))
  (if (or (= left +enc-refused+) (= right +enc-refused+))
      0
      (progn
        (dotimes (i 6)
          (u1-put cpu w i (wrap 6 (ash left (- (* 6 (- 5 i))))))
          (u1-put cpu w (+ i 6) (wrap 6 (ash right (- (* 6 (- 5 i)))))))
        1)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *univac1-times*
    '((bring 445) (load 445) (fill 445) (v-load 485) (y-load 650) (clear 445) (hold 445) (g-store 445)
      (j-store 445) (w-store 485) (z-store 650) (k-move 285) (record 445) (extract 445)
      (shift-right-sign 286) (shift-left-sign 286) (shift-right 286) (skip-or-shift-left 286)
      (add 525) (subtract 525) (x-add 285) (multiply 2150) (negative-multiply 2150) (precision-multiply 2150)
      (divide 3890) (transfer 285) (equality-transfer 365) (threshold-transfer 365) (stop 285)
      (comma-breakpoint 285) (type-in-or-read 3500) (read-backward 3500) (ri-or-read 3500)
      (ri-or-read-back 3500) (print-or-write 3500) (rewind 3500) (write-low 3500) (rewind-interlock 3500))
    "[U1-M53] C-10: microseconds")

  (defun univac1-insn-time (name)
    "the average time of instruction NAME in microseconds ([U1-M53] C-10), or nil"
    (second (assoc name *univac1-times*))))
