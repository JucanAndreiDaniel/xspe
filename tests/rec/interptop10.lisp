;;;; interptop10.lisp - unit test for per-instruction interpreter-fallback counters and top-10 summary (#5147).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(defmacro define-test-gekko-interp-counts ()
  `(define-rec-interp-counts rec
     ,(loop for i in (isa-insn-list 'isa.ppc::ppu)
            collect (cons (insn-index i) (string-downcase (symbol-name (insn-name i)))))))

(define-test-gekko-interp-counts)
(define-rec-interp-counts spu-rec ((0 . "lqa") (1 . "stqa")))

(defun idx-of (name)
  (insn-index (find-insn 'isa.ppc::ppu (intern (string-upcase name) :isa.ppc))))

;; 1. Zero counts -> prints nothing
(host-write-string "zero-begin") (host-newline)
(rec-say-interp-top10)
(host-write-string "zero-end") (host-newline)

;; 2. Populate 14 instructions (including u64 > 2^32 counts and ranks 11..14 excluded)
(dolist (pair '(("psq_l"  . 5000000001)
                ("psq_st" . 4000000002)
                ("ps_madd" . 900000)
                ("rlwinm" . 800000)
                ("ps_mul" . 700000)
                ("ps_add" . 600000)
                ("srawi"  . 500000)
                ("cntlzw" . 400000)
                ("mulhwu" . 300000)
                ("divwu"  . 200000)
                ("psq_lu" . 100000)
                ("psq_stu" . 50000)
                ("lwz"    . 1000)
                ("stw"    . 1)))
  (setf (aref *rec-interp-counts* (idx-of (car pair))) (cdr pair)))

(host-write-string "pass1") (host-newline)
(rec-say-interp-top10)
;; 3. Idempotent (non-destructive scan)
(host-write-string "pass2") (host-newline)
(rec-say-interp-top10)

;; 4. Reset restores silence
(rec-reset-interp-counts)
(host-write-string "reset-begin") (host-newline)
(rec-say-interp-top10)
(host-write-string "reset-end") (host-newline)

;; 5. Secondary prefix label
(setf (aref *spu-rec-interp-counts* 1) 42
      (aref *spu-rec-interp-counts* 0) 7)
(spu-rec-say-interp-top10)
