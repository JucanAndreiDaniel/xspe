;;;; libcbind.lisp - src/lib/libc's declarations on a guest's memory: the functions the nn hooks answer with.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The guest is AArch64 ([AAPCS64]): a char is 8 bits, size_t and a pointer 64, the address space one, int 32
;;;; bits. The primitives of src/lib/libc/form.lisp are loads and stores of the guest's memory here.
;;;;
;;;; The choices are those of the SDK's C library, which is musl's (ScarletNX's libc_std.c, [SCARLETNX]): a
;;;; comparison gives the difference of the first characters that differ, as unsigned chars, and strtok's place is
;;;; NULL when its string is used up *(unverified)*.

(in-package :libc)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setq *libc-bound* t))
(libc-choose :compare :difference)
(libc-choose :tok-exhausted :null)

(deftype libc-obj () '(unsigned-byte 64))
(deftype libc-str () '(unsigned-byte 64))
(deftype libc-place () '(unsigned-byte 64))
(deftype libc-size () '(unsigned-byte 64))
(deftype libc-int () '(signed-byte 32))
(deftype libc-uint () '(unsigned-byte 32))
(deftype libc-uchar () '(unsigned-byte 8))

(defmacro uc (p i) `(os.horizon:wr8 (+ ,p ,i)))
(defmacro set-uc (p i v) `(os.horizon:ww8 (+ ,p ,i) ,v))
(defmacro vset-uc (p i v) `(os.horizon:ww8 (+ ,p ,i) ,v))
(defmacro to-uc (c) `(ldb (byte 8 0) ,c))
(defmacro char-of (c) `(ldb (byte 8 0) ,c))
(defmacro p+ (p i) `(+ ,p ,i))
(defmacro p- (q p) `(- ,q ,p))
(defmacro p= (a b) `(= ,a ,b))
(defmacro null-ptr () 0)
(defmacro nullp (p) `(= ,p 0))
(defmacro inside-p (d s n) `(and (> ,d ,s) (< (- ,d ,s) ,n)))
(defmacro place-get (pl) `(os.horizon:wr64 ,pl))
(defmacro place-set (pl v) `(os.horizon:ww64 ,pl ,v))
;; strtok's place, a guest address, 0 none: one for the program's threads, as the SDK's is
(declaim (type (unsigned-byte 64) os.horizon.nn::*libc-strtok*))
(defparameter os.horizon.nn::*libc-strtok* 0)
(defmacro strtok-state () 'os.horizon.nn::*libc-strtok*)
(defmacro set-strtok-state (v) `(setq os.horizon.nn::*libc-strtok* ,v))
