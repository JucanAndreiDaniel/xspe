;;;; sys.lisp - UNIVAC I Supervisory Control console, Uniservo tape channels, and breakpoint resume tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.univac1)

(defparameter *fails* 0)

(defun chk (what got want)
  (unless (equal got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~S want ~S~%" what got want)))

(defun put-word (cpu a s)
  (let ((cs (u1-word-codes s))
        (i 0))
    (dolist (c cs)
      (u1-put cpu a i c)
      (setq i (+ i 1)))))

(defun mem-word (cpu a)
  (coerce (loop for i below 12 collect (u1-char (u1-get cpu a i))) 'string))

(let ((cpu (make-univac)))
  ;; 1. Uniservo tape write (51m), rewind (61), read forward (11) + transfer rI->mem (30m), read backward (21)
  (univac1-reset-sys cpu)
  (u1-tape-mount cpu 0 4)
  (put-word cpu 200 "HELLO0000001")
  (put-word cpu 259 "WORLD0000060")
  (put-word cpu 0 "510200610000") ; write 60 words from 200 to unit 1; rewind unit 1
  (put-word cpu 1 "110000300300") ; read fwd unit 1 -> rI; copy rI -> 300..359
  (put-word cpu 2 "210000300400") ; read bwd unit 1 -> rI (reversed); copy rI -> 400..459
  (put-word cpu 3 "900000000000") ; stop
  (univac1-run cpu 20)
  (chk "tape-fwd-word0" (mem-word cpu 300) "HELLO0000001")
  (chk "tape-fwd-word59" (mem-word cpu 359) "WORLD0000060")
  (chk "tape-bwd-word0-reversed" (mem-word cpu 400) "0600000DLROW")
  (chk "tape-pos-back-at-0" (aref (univac-tape-pos cpu) 0) 0)

  ;; 2. Rewind with interlock (81) blocks subsequent tape reads until operator clears interlock
  (univac1-reset-sys cpu)
  (u1-tape-mount cpu 0 2)
  (put-word cpu 0 "810000110000") ; rewind w/ interlock unit 1; read fwd unit 1 -> :tape-error
  (univac1-run cpu 5)
  (chk "tape-interlock-set" (aref (univac-tape-interlock cpu) 0) 1)
  (chk "tape-interlock-fault" (univac-exc cpu) +exc-tape-error+)

  ;; 3. Supervisory Control keyboard (10m) and printer capture (50m)
  (univac1-reset-sys cpu)
  (let ((w (make-array 12 :element-type 'u8 :initial-element 0))
        (cs (u1-word-codes "0123456789AB")))
    (loop for c in cs for i from 0 do (setf (aref w i) c))
    (chk "kbd-feed-ok" (u1-kbd-feed cpu w) 1))
  (put-word cpu 0 "100150500150") ; type-in to 150; print word 150
  (put-word cpu 1 "900000000000")
  (univac1-run cpu 10)
  (chk "kbd-type-in-word" (mem-word cpu 150) "0123456789AB")
  (chk "prt-len-12" (univac-prt-len cpu) 12)

  ;; 4. Breakpoint on Qnm stops BEFORE branch; univac1-continue resumes & evaluates Qnm (#38 regression)
  (univac1-reset-sys cpu)
  (u1-set-console cpu (ash 1 3) 0 0 0 0 0 0) ; breakpoint switch 3 ON
  (put-word cpu 500 "000000000042")
  (put-word cpu 0 "B00500L00500") ; rA = rL = 42
  (put-word cpu 1 "000000Q30010") ; skip left; Q3 010 in right half (CR digits 10..12 = 010)
  (put-word cpu 2 "900000000000") ; fall-through stop if Q3 did not branch
  (put-word cpu 10 "C00501900000") ; target: store rA to 501, stop
  (univac1-run cpu 10)
  (chk "bp-q3-stopped" (univac-exc cpu) +exc-breakpoint+)
  (chk "bp-q3-not-yet-branched" (univac-cc cpu) 2)
  (univac1-continue cpu)
  (univac1-run cpu 10)
  (chk "bp-q3-resumed-branched" (mem-word cpu 501) "000000000042")
  (chk "bp-q3-ended-at-stop" (univac-exc cpu) +exc-stop+))

(format t "univac1_sys: ~D failures~%" *fails*)
(when (/= *fails* 0) (error "univac1_sys failed"))
