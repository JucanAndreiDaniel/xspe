;;;; vrultra.lisp - libultra's functions found by their words and taken over, interpreted and recompiled.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A program at 80001000h calls bzero (Ocarina of Time's schedule, :any: inline when recompiled), osGetCount
;;;; (:inline) and bcopy (Paper Mario's schedule, :thunk), each through JAL. bzero's and bcopy's code is only
;;;; the words their patterns hold, followed by BREAKs: if the guest's own code ran, it would raise an
;;;; exception. osGetCount's is whole (MFC0 v0, Count; JR ra; NOP). The scan runs when the CPU reaches the
;;;; entry point (ULTRA-RESET's, as the machine's boot sets it). The run loop (src/rec/n64.lisp's CPU-STEPS)
;;;; interprets (thunks only), then recompiles (bzero and osGetCount inline: the block at each site, real
;;;; x86-64 code, is the HLE's call; bcopy a thunk); each run must end at the program's last word with the bytes bzero cleared,
;;;; the bytes bcopy copied and osGetCount's result in s0, no exception, and the calls taken the ways
;;;; declared. Then the code at bzero's site is overwritten (an overlay): its site is un-marked, and the
;;;; guest's own code (its BREAK) runs.
;;;;
;;;; The calls whose sizes the block knows (bzero's 100 and 8, bcopy's 64: the fold of
;;;; src/rec/mips.lisp, the size set before the JAL or in its slot) are their :inline plans when
;;;; recompiled (REP STOSB, REP MOVSB in the block, no HLE call); the bzero whose size is loaded from
;;;; memory stays a call (its site's HLE); a bcopy of known size whose destination is inside its source
;;;; (the plan's guard fails at run time) is the call too (its site's HLE, which copies backwards).
;;;; A bcopy in a loop has its guard hold five times and fail the sixth: the block's exit is linked by
;;;; then, and the link must not go past the call.
;;;; The instruction after the loop's call counts, so one that runs twice is seen as well.
;;;; Interpreted: 12 HLE calls; recompiled: 6 plans (the loop's site lies in two blocks), 4 calls
;;;; (osGetCount and the unknown bzero inline, the two overlapping bcopys a thunk).
(in-package :rec)

(defconstant +u-data+ #x40000)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *u-main*
    (isa.mips:mips-assemble :vr4300
                   '((lui 4 #x8004) (ori 4 4 #x10) (addiu 5 0 100) (jal #x80002000) (sll 0 0 0)
                     (jal #x80002200) (sll 0 0 0) (addu 16 2 0)
                     (lui 4 #x8004) (lui 5 #x8004) (ori 5 5 #x100) (jal #x80002100) (addiu 6 0 64)
                     (lui 4 #x8004) (ori 4 4 #x200) (jal #x80002000) (addiu 5 0 8)
                     ;; a size the block does not know (loaded: 16, at 40300h): the call stays
                     (lui 8 #x8004) (lw 5 #x300 8) (lui 4 #x8004) (jal #x80002000) (ori 4 4 #x280)
                     ;; a known size whose plan's guard fails (the destination inside the source): the call
                     (lui 4 #x8004) (ori 4 4 #x380) (lui 5 #x8004) (ori 5 5 #x384) (jal #x80002100) (addiu 6 0 16)
                     ;; one site six times, its addresses loaded from the pairs at 403C0h: five that a forward copy
                     ;; gets right, then one whose guard fails, when the block's exit has long been linked
                     (lui 17 #x8004) (addiu 18 0 6)
                     again (lw 4 #x3C0 17) (lw 5 #x3C4 17) (jal #x80002100) (addiu 6 0 16)
                     (addiu 18 18 -1) (bne 18 0 again) (addiu 17 17 8)
                     done (beq 0 0 done) (sll 0 0 0))
                   #x80001000))
  (defparameter *u-bzero*
    (append (isa.mips:mips-assemble :vr4300 '((slti 1 5 12) (bne 1 0 116) (subu 3 0 4) (andi 3 3 3) (beq 3 0 12)
                                     (subu 5 5 3) (swl 0 0 4) (addu 4 4 3))
                           #x80002000)
            '(#x0000000D #x0000000D)))
  (defparameter *u-bcopy*
    (append (isa.mips:mips-assemble :vr4300 '((beq 6 0 108) (addu 7 5 0) (beq 4 5 100) (sll 0 0 0) (slt 1 5 4) (bne 1 0 28)
                                     (sll 0 0 0) (add 2 4 6) (slt 1 5 2) (beq 1 0 12) (sll 0 0 0) (beq 0 0 368))
                           #x80002100)
            '(#x0000000D #x0000000D)))
  (defparameter *u-getcount* (isa.mips:mips-assemble :vr4300 '((mfc0 2 9) (jr 31) (sll 0 0 0)) #x80002200)))

(defmacro define-u-code ()
  (flet ((arr (name l) `(progn (declaim (type (simple-array u32 (,(length l))) ,name))
                               (defparameter ,name (make-array ,(length l) :element-type '(unsigned-byte 32)
                                                               :initial-contents ',l)))))
    `(progn ,(arr '*u-main* *u-main*) ,(arr '*u-bzero* *u-bzero*) ,(arr '*u-bcopy* *u-bcopy*)
            ,(arr '*u-getcount* *u-getcount*)
            (defconstant +u-done+ ,(+ #x80001000 (* 4 (- (length *u-main*) 2)))))))

(define-u-code)

(defmacro u-put (at words)
  `(dotimes (i (length ,words)) (isa.mips::mips-bus-write32 (+ ,at (* 4 i)) (aref ,words i))))

(declaim (type isa.mips::mips *u*))
(defvar *u* (isa.mips::make-mips))

(defun u-init ()
  (u-put #x1000 *u-main*) (u-put #x2000 *u-bzero*) (u-put #x2100 *u-bcopy*) (u-put #x2200 *u-getcount*)
  (dotimes (i 256) (isa.mips::mips-bus-write32 (+ +u-data+ (* 4 i)) (wrap 32 (* (+ i 1) #x9E3779B9))))
  (isa.mips::mips-bus-write32 (+ +u-data+ #x300) 16)
  ;; the loop's pairs, source and destination
  (dotimes (i 6)
    (isa.mips::mips-bus-write32 (+ +u-data+ #x3C0 (* 8 i)) (if (= i 5) #x80040320 #x80040340))
    (isa.mips::mips-bus-write32 (+ +u-data+ #x3C4 (* 8 i)) (if (= i 5) #x80040324 #x80040360)))
  (isa.mips::mips-reset *u* #x80001000)
  (setf (aref (isa.mips::mips-cop0 *u*) 12) 0)
  (setf (isa.mips::mips-cycles *u*) #x2468)             ; Count 1234h (half the cycles)
  (sys.n64.libultra:ultra-reset #x80001000 (* 8 1024 1024))
  (setq sys.n64.libultra:*ultra-calls* 0 sys.n64.libultra:*ultra-sites* 0 *rec-ultra-inline* 0 *rec-call-plans* 0))

(defun u-byte (p) (declare (type u32 p)) (isa.mips::mips-load 8 p))

(defun u-run (on)
  "the program with the recompiler ON (1) or off -> the steps the run loop took"
  (declare (type u32 on))
  (let ((n 0) (steps 0))
    (declare (type u32 n steps))
    (u-init)
    (setq *rec-enabled* on)
    (loop
      (when (or (= (isa.mips::mips-pc *u*) +u-done+) (u-break-p) (> steps 2000)) (return))
      (setq sys.n64::*budget* 1000 steps (+ steps 1))
      (setq n (+ n (sys.n64::cpu-steps *u* 1))))
    (setq *rec-enabled* 1)
    (host-write-string (if (= on 1) "recompiled:" "interpreted:"))
    (host-write-string " sites ") (host-write-udec sys.n64.libultra:*ultra-sites*)
    (host-write-string ", calls ") (host-write-udec sys.n64.libultra:*ultra-calls*)
    (host-write-string " (inline ") (host-write-udec *rec-ultra-inline*) (host-write-string ")")
    (host-write-string ", call sites as their plan ") (host-write-udec *rec-call-plans*)
    (host-write-string (if (= (isa.mips::mips-pc *u*) +u-done+) ", at the end" ", NOT at the end"))
    (host-write-string (if (u-break-p) ", a BREAK" ", no exception"))
    ;; bzero's two calls: 100 bytes from 40010h, 8 from 40200h; their neighbours kept
    (let ((ok 1))
      (declare (type u32 ok))
      (dotimes (i 100) (unless (= (u-byte (+ +u-data+ #x10 i)) 0) (setq ok 0)))
      (dotimes (i 8) (unless (= (u-byte (+ +u-data+ #x200 i)) 0) (setq ok 0)))
      (dotimes (i 16) (unless (= (u-byte (+ +u-data+ #x280 i)) 0) (setq ok 0)))
      (when (= (u-byte (+ +u-data+ #x290)) 0) (setq ok 0))
      (when (= (u-byte (+ +u-data+ #x74)) 0) (setq ok 0))
      (when (= (u-byte (+ +u-data+ #x208)) 0) (setq ok 0))
      (host-write-string (if (= ok 1) ", bzero's bytes" ", bzero's bytes WRONG")))
    ;; bcopy: 64 bytes from 40000h (bzero cleared 40010h-40073h before) to 40100h
    (let ((ok 1))
      (declare (type u32 ok))
      (dotimes (i 64)
        (unless (= (u-byte (+ +u-data+ #x100 i))
                   (if (< i #x10) (ldb (byte 8 (* 8 (- 3 (mod i 4)))) (wrap 32 (* (+ (floor i 4) 1) #x9E3779B9))) 0))
          (setq ok 0)))
      ;; the overlapping one: 16 bytes from 40380h to 40384h, as a backward copy leaves them
      (dotimes (i 16)
        (unless (= (u-byte (+ +u-data+ #x384 i))
                   (ldb (byte 8 (* 8 (- 3 (mod i 4)))) (wrap 32 (* (+ (floor (+ #x380 i) 4) 1) #x9E3779B9))))
          (setq ok 0)))
      (host-write-string (if (= ok 1) ", bcopy's bytes" ", bcopy's bytes WRONG")))
    ;; the loop's: 16 bytes from 40340h to 40360h, and from 40320h to 40324h backwards
    (let ((ok 1))
      (declare (type u32 ok))
      (dotimes (i 16)
        (unless (and (= (u-byte (+ +u-data+ #x360 i)) (u-byte (+ +u-data+ #x340 i)))
                     (= (u-byte (+ +u-data+ #x324 i))
                        (ldb (byte 8 (* 8 (- 3 (mod i 4)))) (wrap 32 (* (+ (floor (+ #x320 i) 4) 1) #x9E3779B9)))))
          (setq ok 0)))
      (host-write-string (if (= ok 1) ", the loop's bytes" ", the loop's bytes WRONG")))
    (host-write-string ", s0 ") (host-write-hex (aref (isa.mips::mips-gpr *u*) 16) 16)
    (host-newline)
    n))

(defun u-break-p ()
  "did the CPU take a breakpoint exception (Cause's code 9)?"
  (= (ldb (byte 5 2) (aref (isa.mips::mips-cop0 *u*) 13)) 9))

(defun u-overlay ()
  "bzero's first word written over (a BREAK) after the scan: the guest's own code runs"
  (u-init)
  (let ((steps 0))
    (declare (type u32 steps))
    ;; the scan, at the entry point, then the overlay
    (setq sys.n64::*budget* 1)
    (sys.n64::cpu-steps *u* 1)
    (isa.mips::mips-bus-write32 #x2000 #x0000000D)
    (rec-reset)
    (loop
      (when (or (= (isa.mips::mips-pc *u*) +u-done+) (u-break-p) (> steps 2000)) (return))
      (setq sys.n64::*budget* 1000 steps (+ steps 1))
      (sys.n64::cpu-steps *u* 1))
    (host-write-string "overlay at bzero: ")
    (host-write-string (if (u-break-p) "the guest's code ran (its BREAK)" "NO BREAK"))
    (host-write-string ", calls ") (host-write-udec sys.n64.libultra:*ultra-calls*)
    (host-newline)))

(define-entry main "main" ()
  (rec-reset)
  (u-run 0)
  (rec-reset)
  (u-run 1)
  (host-write-string "blocks entered ") (host-write-udec (rec-entered))
  (host-write-string ", through links ") (host-write-udec (rec-linked)) (host-newline)
  (u-overlay))

#-ctil (main)
