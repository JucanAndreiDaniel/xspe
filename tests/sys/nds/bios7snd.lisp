;;;; bios7snd.lisp - the BIOS7's sound tables through its calls 1Ah, 1Bh, 1Ch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Only the static subset (docs/lisp.md): ctil evaluates it (nds_bios7_sound,
;;;; with runboot.lisp) and lowers it to C (lower_nds_bios7_sound); both must
;;;; print tests/golden/nds_bios7_sound.out. For each call: the entries at the
;;;; table's start, middle and end, one past the end (0, said once in the run),
;;;; and the sum of all. By hand: the sine's entry 32 is 32767 sin(45 degrees) = 23170 (5A82h); the
;;;; pitch's 384 is 65536 (2^(1/2) - 1) = 27146 (6A0Ah); the volume's last is
;;;; 127 (7Fh), a channel's loudest.

(in-package :sys.nds)

(defun t-swi (number index)
  (declare (type u32 number index))
  (setf (gr 0) index)
  (bios7-swi number)
  (gr 0))

(defun t-table (number size)
  (declare (type u32 number size))
  (host-write-hex number 2)
  (host-write-string "h:")
  (dotimes (k 5)
    (host-write-string " ")
    (host-write-hex (t-swi number (case k (0 0) (1 1) (2 (ash size -1)) (3 (- size 1)) (t size))) 4))
  (let ((sum 0))
    (declare (type u32 sum))
    (dotimes (i size) (setq sum (wrap 32 (+ sum (t-swi number i)))))
    (host-write-string ", sum ")
    (host-write-hex sum 8))
  (host-newline)
  nil)

(define-entry main "main" ()
  (setq *fmt-verbose* 0)
  (board-power-on)
  (t-table #x1A 64)
  (t-table #x1B 768)
  (t-table #x1C 724)
  0)
