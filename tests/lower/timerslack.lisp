;;;; timerslack.lisp - on Linux the program's threads wait with a timer slack of 1 ns
;; SPDX-License-Identifier: GPL-3.0-or-later
;; A timed wait of a Linux thread ends up to its timer slack late, 50000 ns
;; unless set: the unix resolute's main sets 1 ns before anything runs, and
;; a thread started later inherits it (tools/ctil/resolute/unix/unix.c). The
;; test's own host function (lower/timerslack.c) reads the slack of the
;; calling thread, or of a thread it starts. tests/CMakeLists.txt:
;; lower_timerslack, on Linux only.
(in-package :core)

(defhost host-test-timer-slack ((thread (unsigned-byte 8))) (unsigned-byte 64)
  1)

(define-entry main "main" ()
  (host-write-string "timer slack of the main thread, ns: ")
  (host-write-udec (host-test-timer-slack 0))
  (host-newline)
  (host-write-string "timer slack of a thread it starts, ns: ")
  (host-write-udec (host-test-timer-slack 1))
  (host-newline)
  0)
