;;;; guestprof.lisp - tests for src/core/guestprof.lisp on a small toy CPU (eval and lowered).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Covers all 6 classes (:timer-poll, :timer-dev, :dev-poll, :ram-loop, :halted, :work),
;;;; moving-address checksum loops (:work), two helper calls in straight code (:work),
;;;; unified-bus instruction fetch exclusion (guest-prof-in-fetch), PC-relative literal loads,
;;;; quiet vs non-quiet device reads, others-quiet split, stretch histogram + ext-change splits,
;;;; wait-turn skips (guest-prof-skip), and top-10 selection out of 12 distinct loops.

(in-package :core)

(declaim (type u8 *toy-other-quiet* *toy-dev-quiet*)
         (type u32 *toy-pc* *toy-r0* *toy-r1* *toy-r2* *gp-fails*)
         (type (simple-array u32 (64)) *toy-mem*))
(defparameter *toy-other-quiet* 1)
(defparameter *toy-dev-quiet* 1)
(defparameter *toy-pc* 0)
(defparameter *toy-r0* 0)
(defparameter *toy-r1* 0)
(defparameter *toy-r2* 0)
(defparameter *gp-fails* 0)
(defparameter *toy-mem* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))

(define-guest-prof-cpu toy
  :label "toy"
  :quiet-others *toy-other-quiet*
  :pc-bits 32)

(define-guest-prof-reads toy-io-read (a)
  (#x1000 4 :kind :timer)
  (#x2000 4 :kind :dev :until *toy-dev-quiet*))

;; Unified bus helper: fetches wrap this in GUEST-PROF-IN-FETCH so only data loads note RAM reads.
(defun toy-bus-read32 (addr)
  (declare (type u32 addr))
  (cond ((< addr #x1000)
         (guest-prof-note-ram-read addr)
         (aref *toy-mem* (logand (ash addr -2) 63)))
        (t
         (toy-io-read addr)
         0)))

(defun toy-bus-write32 (addr v)
  (declare (type u32 addr v))
  (cond ((< addr #x1000)
         (guest-prof-note-ram-write)
         (setf (aref *toy-mem* (logand (ash addr -2) 63)) v))
        (t
         (guest-prof-note-dev-write)))
  nil)

(defun toy-fetch (pc)
  (declare (type u32 pc))
  (guest-prof-in-fetch (toy-bus-read32 pc)))

(defun gp-chk (ok code)
  (declare (type u8 ok) (type u32 code))
  (when (= ok 0)
    (setq *gp-fails* (+ *gp-fails* 1))
    (host-write-string "FAIL code=")
    (host-write-udec code)
    (host-newline))
  nil)

;; Run one synthetic instruction at PC: fetch from unified bus, then execute action KIND.
;; KIND: 0=alu, 1=ram-ld(arg), 2=ram-st(arg), 3=io-rd(arg), 4=io-wr(arg)
(defun toy-do (pc kind arg)
  (declare (type u32 pc kind arg))
  (guest-prof-step toy pc
    (let ((w (toy-fetch pc)))
      (declare (type u32 w) (ignorable w))
      (cond ((= kind 1) (setq *toy-r0* (toy-bus-read32 arg)))
            ((= kind 2) (toy-bus-write32 arg *toy-r0*))
            ((= kind 3) (setq *toy-r1* (toy-bus-read32 arg)))
            ((= kind 4) (toy-bus-write32 arg *toy-r1*)))))
  nil)

(defun test-1-delay-and-fetch ()
  ;; Plain countdown delay loop (no data loads, only unified-bus instruction fetches) -> 100% :work.
  (guest-prof-reset toy)
  (setq *toy-other-quiet* 1)
  (dotimes (i 20)
    (declare (ignorable i))
    (toy-do #x0100 0 0)
    (toy-do #x0104 0 0)
    (toy-do #x0108 0 0))
  (guest-prof-flush toy)
  (gp-chk (if (= (guest-prof-insns toy :work) 60) 1 0) 101)
  (gp-chk (if (= (guest-prof-insns toy :ram-loop) 0) 1 0) 102)
  (gp-chk (if (= (guest-prof-stretch-max toy) 0) 1 0) 103)
  nil)

(defun test-2-two-calls-straight ()
  ;; Two calls to a 3-insn helper reading a timer/RAM flag in straight code within 64 insns -> 100% :work.
  ;; Run a 20-insn straight-code preamble first so ring-len >= 2*d (as in any steady-state run),
  ;; ensuring the two-turn threshold (mrun > d) — not ring warm-up — is what rejects the 2nd call.
  (guest-prof-reset toy)
  (setq *toy-other-quiet* 1)
  (dotimes (i 20)
    (toy-do (+ #x0180 (* i 4)) 0 0))
  (toy-do #x0200 0 0)       ; call 1
  (toy-do #x0080 3 #x1000)  ; helper: timer read
  (toy-do #x0084 1 #x0040)  ; helper: ram read
  (toy-do #x0088 0 0)       ; helper: return
  (toy-do #x0204 0 0)       ; straight code between calls
  (toy-do #x0208 0 0)
  (toy-do #x020C 0 0)
  (toy-do #x0210 0 0)       ; call 2
  (toy-do #x0080 3 #x1000)  ; helper again (distance 8, ring-len >= 28 >= 2*8)
  (toy-do #x0084 1 #x0040)
  (toy-do #x0088 0 0)
  (toy-do #x0214 0 0)       ; after call 2
  (guest-prof-flush toy)
  (gp-chk (if (= (guest-prof-insns toy :work) 32) 1 0) 201)
  (gp-chk (if (= (guest-prof-insns toy :timer-poll) 0) 1 0) 202)
  (gp-chk (if (= (guest-prof-insns toy :ram-loop) 0) 1 0) 203)
  (gp-chk (if (= (guest-prof-stretch-max toy) 0) 1 0) 204)
  nil)

(defun test-3-checksum-and-literal ()
  ;; Checksum loop: reads a constant PC-relative literal pool slot (#x00F0) AND moving RAM data
  ;; (#x0200 + 4*i), writes nothing -> MUST stay 100% :work (0 :ram-loop).
  (guest-prof-reset toy)
  (setq *toy-other-quiet* 1)
  (dotimes (i 20)
    (toy-do #x0300 1 #x00F0)                    ; PC-relative literal load
    (toy-do #x0304 1 (+ #x0200 (* i 4)))        ; moving buffer load
    (toy-do #x0308 0 0)                         ; accumulate
    (toy-do #x030C 0 0))                        ; branch back
  (guest-prof-flush toy)
  (gp-chk (if (= (guest-prof-insns toy :work) 80) 1 0) 301)
  (gp-chk (if (= (guest-prof-insns toy :ram-loop) 0) 1 0) 302)
  (gp-chk (if (= (guest-prof-stretch-max toy) 0) 1 0) 303)
  nil)

(defun test-4-ram-flag-and-quiet ()
  ;; RAM-flag loop: 22 turns x 3 insns = 66 insns. Turns 1..2 (6 insns) warm-up -> :work;
  ;; turns 3..22 (60 insns) -> :ram-loop. First 12 turns others-quiet=1 (6 work + 30 ram-loop),
  ;; last 10 turns others-quiet=0 (30 ram-loop).
  (guest-prof-reset toy)
  (dotimes (i 22)
    (setq *toy-other-quiet* (if (< i 12) 1 0))
    (toy-do #x0400 1 #x0040)
    (toy-do #x0404 0 0)
    (toy-do #x0408 0 0))
  (guest-prof-flush toy)
  (gp-chk (if (= (guest-prof-insns toy :work) 6) 1 0) 401)
  (gp-chk (if (= (guest-prof-insns toy :ram-loop) 60) 1 0) 402)
  (gp-chk (if (= (guest-prof-insns-quiet toy :ram-loop) 30) 1 0) 403)
  (gp-chk (if (= (guest-prof-stretch-max toy) 60) 1 0) 404)
  (gp-chk (if (= (guest-prof-hist-count toy 5) 1) 1 0) 405)   ; bucket 5 = [32..63]
  (gp-chk (if (= (guest-prof-hist-insns toy 5) 60) 1 0) 406)
  nil)

(defun test-5-timer-and-timer-dev-and-dev ()
  ;; Test :timer-poll (with PC-relative literal load), :timer-dev, quiet :dev-poll, non-quiet :dev-poll,
  ;; RAM-write loop (:work) and dev-write loop (:work).
  (guest-prof-reset toy)
  (setq *toy-other-quiet* 1 *toy-dev-quiet* 1)
  ;; (a) pure timer poll with PC-relative literal load: 12 turns x 3 = 36 -> 6 work + 30 timer-poll (stretch 30, b4)
  (dotimes (i 12)
    (declare (ignorable i))
    (toy-do #x0500 1 #x00F4)  ; literal pool load of timer addr
    (toy-do #x0504 3 #x1000)  ; timer read
    (toy-do #x0508 0 0))
  (guest-prof-ext-change toy)
  ;; (b) timer + quiet device mix: 12 turns x 4 = 48 -> 8 work + 40 timer-dev (stretch 40, b5)
  (dotimes (i 12)
    (declare (ignorable i))
    (toy-do #x0520 3 #x1000)  ; timer read
    (toy-do #x0524 3 #x2000)  ; quiet device read
    (toy-do #x0528 0 0)
    (toy-do #x052C 0 0))
  (guest-prof-ext-change toy)
  ;; (c) quiet device poll: 12 turns x 3 = 36 -> 6 work + 30 dev-poll (stretch 30, b4)
  (dotimes (i 12)
    (declare (ignorable i))
    (toy-do #x0540 3 #x2000)
    (toy-do #x0544 0 0)
    (toy-do #x0548 0 0))
  (guest-prof-ext-change toy)
  ;; (d) non-quiet device poll (#x2004 undeclared -> non-quiet): 12 turns x 3 = 36 -> 6 work + 30 dev-poll, 0 stretch!
  (dotimes (i 12)
    (declare (ignorable i))
    (toy-do #x0560 3 #x2004)
    (toy-do #x0564 0 0)
    (toy-do #x0568 0 0))
  ;; (e) memcpy-like RAM read+write loop: 10 turns x 3 = 30 -> 30 work
  (dotimes (i 10)
    (declare (ignorable i))
    (toy-do #x0580 1 #x0040)
    (toy-do #x0584 2 #x0044)
    (toy-do #x0588 0 0))
  ;; (f) device write loop: 10 turns x 3 = 30 -> 30 work
  (dotimes (i 10)
    (declare (ignorable i))
    (toy-do #x05A0 3 #x1000)
    (toy-do #x05A4 4 #x2000)
    (toy-do #x05A8 0 0))
  (guest-prof-flush toy)
  (gp-chk (if (= (guest-prof-insns toy :timer-poll) 30) 1 0) 501)
  (gp-chk (if (= (guest-prof-insns toy :timer-dev) 40) 1 0) 502)
  (gp-chk (if (= (guest-prof-insns toy :dev-poll) 60) 1 0) 503)
  (gp-chk (if (= (guest-prof-insns toy :ram-loop) 0) 1 0) 504)
  (gp-chk (if (= (guest-prof-insns toy :work) (+ 6 8 6 6 30 30)) 1 0) 505)
  ;; Stretches: 30 (b4), 40 (b5), 30 (b4); non-quiet dev-poll added 0 stretch!
  (gp-chk (if (= (guest-prof-stretch-max toy) 40) 1 0) 506)
  (gp-chk (if (= (guest-prof-hist-count toy 4) 2) 1 0) 507)
  (gp-chk (if (= (guest-prof-hist-insns toy 4) 60) 1 0) 508)
  (gp-chk (if (= (guest-prof-hist-count toy 5) 1) 1 0) 509)
  (gp-chk (if (= (guest-prof-hist-insns toy 5) 40) 1 0) 510)
  nil)

(defun test-6-halt-ext-and-skip ()
  ;; Halted stretches split by ext-change, plus wait-turn skip.
  (guest-prof-reset toy)
  (setq *toy-other-quiet* 1)
  (guest-prof-halt toy 200)
  (guest-prof-ext-change toy)
  (setq *toy-other-quiet* 0)
  (guest-prof-halt toy 50)
  (guest-prof-ext-change toy)
  (setq *toy-other-quiet* 1)
  (guest-prof-skip toy #x0800 :ram-loop 500 125)
  (guest-prof-flush toy)
  (gp-chk (if (= (guest-prof-insns toy :halted) 250) 1 0) 601)
  (gp-chk (if (= (guest-prof-insns-quiet toy :halted) 200) 1 0) 602)
  (gp-chk (if (= (guest-prof-insns toy :ram-loop) 500) 1 0) 603)
  (gp-chk (if (= (guest-prof-stretch-max toy) 500) 1 0) 604)
  (gp-chk (if (= (guest-prof-hist-count toy 7) 1) 1 0) 605)   ; 200 in [128..255]
  (gp-chk (if (= (guest-prof-hist-count toy 5) 1) 1 0) 606)   ; 50 in [32..63]
  (gp-chk (if (= (guest-prof-hist-count toy 8) 1) 1 0) 607)   ; 500 in [256..511]
  nil)

(defun run-loop-at (base turns kind arg)
  (declare (type u32 base turns kind arg))
  (guest-prof-ext-change toy)
  (dotimes (i turns)
    (declare (ignorable i))
    (toy-do base kind arg)
    (toy-do (+ base 4) 0 0))
  nil)

(defun test-7-top-ten-and-report ()
  ;; 12 distinct loops in scrambled order -> report must print the top 10 in descending insns order,
  ;; omitting the 2 smallest (#x1000 with 4 insns and #x1100 with 6 insns).
  (guest-prof-reset toy)
  (setq *toy-other-quiet* 1 *toy-dev-quiet* 1)
  (run-loop-at #x1000 4 3 #x1000)    ; 2*2=4   timer-poll (excluded #12)
  (run-loop-at #x1500 22 3 #x2000)   ; 20*2=40 dev-poll   (#3)
  (run-loop-at #x1100 5 1 #x0040)    ; 3*2=6   ram-loop   (excluded #11)
  (run-loop-at #x1A00 52 3 #x1000)   ; 50*2=100 timer-poll (#1)
  (run-loop-at #x1200 7 3 #x1000)    ; 5*2=10  timer-poll (#10)
  (run-loop-at #x1900 32 1 #x0040)   ; 30*2=60 ram-loop   (#2)
  (run-loop-at #x1300 10 3 #x2000)   ; 8*2=16  dev-poll   (#9)
  (run-loop-at #x1800 17 3 #x1000)   ; 15*2=30 timer-poll (#5)
  (run-loop-at #x1400 12 1 #x0040)   ; 10*2=20 ram-loop   (#8)
  (run-loop-at #x1700 15 3 #x2000)   ; 13*2=26 dev-poll   (#6)
  (run-loop-at #x1600 14 1 #x0040)   ; 12*2=24 ram-loop   (#7)
  ;; #4: timer-dev loop at #x1B00: 14 turns x 3 = 42 insns (12*3 = 36 timer-dev)
  (guest-prof-ext-change toy)
  (dotimes (i 14)
    (declare (ignorable i))
    (toy-do #x1B00 3 #x1000)
    (toy-do #x1B04 3 #x2000)
    (toy-do #x1B08 0 0))
  (guest-prof-ext-change toy)
  (setq *toy-other-quiet* 0)
  (guest-prof-halt toy 20)
  (guest-prof-report toy)
  nil)

(define-entry main "main" ()
  (setq *gp-fails* 0)
  (test-1-delay-and-fetch)
  (test-2-two-calls-straight)
  (test-3-checksum-and-literal)
  (test-4-ram-flag-and-quiet)
  (test-5-timer-and-timer-dev-and-dev)
  (test-6-halt-ext-and-skip)
  (test-7-top-ten-and-report)
  (if (= *gp-fails* 0)
      (progn
        (host-write-string "core_guestprof: all assertions passed")
        (host-newline)
        0)
      (progn
        (host-write-string "core_guestprof: FAILED count=")
        (host-write-udec *gp-fails*)
        (host-newline)
        1)))

#-ctil (main)
