;; SPDX-License-Identifier: GPL-3.0-or-later
;; Positive lowered C99 test for DEFLOCK :NEVER, HOST-DOES, WITHOUT-LOCK, and LOCK-ALLOW (#5210).
(in-package :core)

(declaim (type (unsigned-byte 32) *ln-depth*))
(defparameter *ln-depth* 0)

(defun ln-take () (setq *ln-depth* (+ *ln-depth* 1)) nil)
(defun ln-drop () (setq *ln-depth* (- *ln-depth* 1)) nil)
(defun ln-enter () (ln-take) nil)
(defun ln-leave () (ln-drop) nil)

(defun ln-fake-io (x)
  (declare (type (unsigned-byte 32) x))
  (+ x 10))

(defun ln-fake-compile (x)
  (declare (type (unsigned-byte 32) x))
  (+ x 20))

(deflock ln :take ln-take :release ln-drop :never (:file :compile))
(host-does :file ln-fake-io)
(host-does :compile ln-fake-compile)

;; Helper that calls forbidden ops, safe whenever called unlocked or under without-lock
(defun ln-io-chain (x)
  (declare (type (unsigned-byte 32) x))
  (+ (ln-fake-io x) (ln-fake-compile x)))

;; Balanced helper with dotimes loop: takes lock, loops, drops lock -> caller remains unlocked
(defun ln-balanced (x)
  (declare (type (unsigned-byte 32) x))
  (ln-enter)
  (let ((r x))
    (declare (type (unsigned-byte 32) r))
    (dotimes (i 3)
      (setq r (+ r 1)))
    (ln-leave)
    r))

;; User macro expanding to without-lock (verifies single-step mexpand1 recognizes without-lock)
(defmacro with-ln-unlocked (&body body)
  `(without-lock (ln) ,@body))

;; Temporarily drops lock via without-lock (through user macro) around forbidden call, then re-acquires
(defun ln-drop-around (x)
  (declare (type (unsigned-byte 32) x))
  (ln-leave)
  (let ((r (with-ln-unlocked (ln-io-chain x))))
    (declare (type (unsigned-byte 32) r))
    (ln-enter)
    r))

;; Known allowlisted legacy caller (with :issue)
(defun ln-legacy (x)
  (declare (type (unsigned-byte 32) x))
  (ln-fake-io x))
(lock-allow ln :file ln-legacy :issue 5210)

;; Direct lock-allow on a host-does function itself
(defun ln-direct-allow (x)
  (declare (type (unsigned-byte 32) x))
  (+ x 30))
(host-does :file ln-direct-allow)
(lock-allow ln :file ln-direct-allow :issue 5210)

(define-entry main "main" ()
  (let ((a (ln-io-chain 1))
        (b (ln-balanced 2))
        (c (ln-fake-io 3))
        (d 0)
        (e 0)
        (g 0))
    (declare (type (unsigned-byte 32) a b c d e g))
    ;; Clean loop: forbidden call runs unlocked before lock acquire, lock released before backedge
    (dotimes (i 2)
      (setq g (+ g (ln-fake-io i)))
      (ln-enter)
      (ln-leave))
    (ln-enter)
    (setq d (ln-drop-around 4))
    (setq e (+ (ln-legacy 5) (ln-direct-allow 1)))
    (ln-leave)
    (let ((f (ln-fake-compile 6)))
      (declare (type (unsigned-byte 32) f))
      (host-write-udec a) (host-write-char 32)
      (host-write-udec b) (host-write-char 32)
      (host-write-udec c) (host-write-char 32)
      (host-write-udec d) (host-write-char 32)
      (host-write-udec e) (host-write-char 32)
      (host-write-udec f) (host-write-char 32)
      (host-write-udec g) (host-write-char 32)
      (host-write-udec *ln-depth*)
      (host-newline)))
  nil)

#-ctil (main)
