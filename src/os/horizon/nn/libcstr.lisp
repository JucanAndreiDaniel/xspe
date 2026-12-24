;;;; libcstr.lisp - libc_str: the C library's string and memory functions on guest memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; After ScarletNX's src/nx/nn/libc_std.c ([SCARLETNX]).
;;;;
;;;; The functions of string.h that a module exports ([C23] 7.26
;;;; *(unverified)*), strcasecmp and its kin (POSIX strings.h), and BSD's
;;;; strlcpy and strlcat, as the SDK's C library does them: that library is
;;;; musl's (ScarletNX's libc_std.c), and only its C locale exists.
;;;;
;;;; What a function does is declared once, in src/lib/libc (ISO C's, and
;;;; POSIX's over it): a hook here is its prototype and a call of it, with
;;;; libcbind.lisp's guest memory and the SDK's choices. Only what the SDK has
;;;; beyond those is written here.
;;;;
;;;; memset_s is C11's (annex K): the bytes set up to the destination's
;;;; size, and EINVAL (22) when more were asked or the destination is NULL,
;;;; as ScarletNX does it.

(in-package :os.horizon.nn)

(defconstant +libc-einval+ 22)

(defun libc-reset ()
  (setq *libc-strtok* 0)
  nil)

;;; ---- memory ------------------------------------------------------------------------------------------------------

(defhook libc-memcmp "memcmp"
  :family libc-str :ret :i32 :args ((a :addr) (b :addr) (n :u64))
  :effects :none
  (libc:lc-memcmp a b n))

(defhook libc-memchr "memchr"
  :family libc-str :ret :addr :args ((s :addr) (ch :i32) (n :u64))
  :effects :none
  (libc:lc-memchr s ch n))

(defhook libc-memset-s "memset_s"
  :family libc-str :ret :i32 :args ((dst :addr) (size :u64) (ch :i32) (n :u64))
  :effects ((:writes dst size))
  (if (= dst 0)
      +libc-einval+
      (progn (libc:lc-memset dst ch (if (< n size) n size))
             (if (> n size) +libc-einval+ 0))))

;;; ---- lengths and comparisons ------------------------------------------------------------------------------------

(defhook libc-strlen "strlen"
  :family libc-str :ret :u64 :args ((s :addr))
  :effects :none
  (libc:lc-strlen s))
(defhook libc-strnlen "strnlen"
  :family libc-str :ret :u64 :args ((s :addr) (n :u64))
  :effects :none
  (libc:lc-strnlen s n))
(defhook libc-strcmp "strcmp"
  :family libc-str :ret :i32 :args ((a :addr) (b :addr))
  :effects :none
  (libc:lc-strcmp a b))
(defhook libc-strcoll "strcoll"
  :family libc-str :ret :i32 :args ((a :addr) (b :addr))
  :effects :none
  (libc:lc-strcoll a b))
(defhook libc-strncmp "strncmp"
  :family libc-str :ret :i32 :args ((a :addr) (b :addr) (n :u64))
  :effects :none
  (libc:lc-strncmp a b n))
(defhook libc-strcasecmp "strcasecmp"
  :family libc-str :ret :i32 :args ((a :addr) (b :addr))
  :effects :none
  (libc:lc-strcasecmp a b))
(defhook libc-strncasecmp "strncasecmp"
  :family libc-str :ret :i32 :args ((a :addr) (b :addr) (n :u64))
  :effects :none
  (libc:lc-strncasecmp a b n))
(defhook libc-strncasecmp-l "strncasecmp_l"
  :family libc-str :ret :i32 :args ((a :addr) (b :addr) (n :u64) (locale :addr))
  :effects :none
  (libc:lc-strncasecmp a b n))

;;; ---- copies ------------------------------------------------------------------------------------------------------

(defhook libc-strcpy "strcpy"
  :family libc-str :ret :addr :args ((dst :addr) (src :addr))
  :effects ((:writes dst (:text src)) (:reads src (:text src)))
  (libc:lc-strcpy dst src))

(defhook libc-stpcpy "stpcpy"
  :family libc-str :ret :addr :args ((dst :addr) (src :addr))
  :effects ((:writes dst (:text src)) (:reads src (:text src)))
  (let ((n (libc:lc-strlen src)))
    (declare (type (unsigned-byte 64) n))
    (libc:lc-memcpy dst src (+ n 1))
    (+ dst n)))

(defhook libc-strncpy "strncpy"
  :family libc-str :ret :addr :args ((dst :addr) (src :addr) (n :u64))
  :effects ((:writes dst n) (:reads src n))
  (libc:lc-strncpy dst src n))

(defhook libc-strcat "strcat"
  :family libc-str :ret :addr :args ((dst :addr) (src :addr))
  :effects ((:writes dst (:text dst src)) (:reads dst (:text dst)) (:reads src (:text src)))
  (libc:lc-strcat dst src))

(defhook libc-strncat "strncat"
  :family libc-str :ret :addr :args ((dst :addr) (src :addr) (n :u64))
  :effects ((:writes dst (:text dst src)) (:reads dst (:text dst)) (:reads src (:text src)))
  (libc:lc-strncat dst src n))

;; the length of the string they tried to make
(defun str-lcpy (dst src n)
  (declare (type (unsigned-byte 64) dst src n))
  (let ((len (libc:lc-strlen src)))
    (declare (type (unsigned-byte 64) len))
    (when (/= n 0)
      (let ((k (if (< len (- n 1)) len (- n 1))))
        (declare (type (unsigned-byte 64) k))
        (libc:lc-memcpy dst src k)
        (ww8 (+ dst k) 0)))
    len))

(defhook libc-strlcpy "strlcpy"
  :family libc-str :ret :u64 :args ((dst :addr) (src :addr) (n :u64))
  :effects ((:writes dst n) (:reads src (:text src)))
  (str-lcpy dst src n))

(defhook libc-strlcat "strlcat"
  :family libc-str :ret :u64 :args ((dst :addr) (src :addr) (n :u64))
  :effects ((:writes dst n) (:reads dst n) (:reads src (:text src)))
  (let ((had (libc:lc-strnlen dst n)))
    (declare (type (unsigned-byte 64) had))
    (if (= had n)
        (+ n (libc:lc-strlen src))
        (+ had (str-lcpy (+ dst had) src (- n had))))))

;;; ---- searches ----------------------------------------------------------------------------------------------------

;; the byte CH (as a char) in S, its terminator too
(defhook libc-strchr "strchr"
  :family libc-str :ret :addr :args ((s :addr) (ch :i32))
  :effects :none
  (libc:lc-strchr s ch))

(defhook libc-strrchr "strrchr"
  :family libc-str :ret :addr :args ((s :addr) (ch :i32))
  :effects :none
  (libc:lc-strrchr s ch))

(defhook libc-strstr "strstr"
  :family libc-str :ret :addr :args ((s :addr) (sub :addr))
  :effects :none
  (libc:lc-strstr s sub))
(defhook libc-strcasestr "strcasestr"
  :family libc-str :ret :addr :args ((s :addr) (sub :addr))
  :effects :none
  (libc:lc-strcasestr s sub))

(defhook libc-strpbrk "strpbrk"
  :family libc-str :ret :addr :args ((s :addr) (set :addr))
  :effects :none
  (libc:lc-strpbrk s set))

(defhook libc-strspn "strspn"
  :family libc-str :ret :u64 :args ((s :addr) (set :addr))
  :effects :none
  (libc:lc-strspn s set))
(defhook libc-strcspn "strcspn"
  :family libc-str :ret :u64 :args ((s :addr) (set :addr))
  :effects :none
  (libc:lc-strcspn s set))

(defhook libc-strtok "strtok"
  :family libc-str :ret :addr :args ((s :addr) (delim :addr))
  (libc:lc-strtok s delim))

(defhook libc-strtok-r "strtok_r"
  :family libc-str :ret :addr :args ((s :addr) (delim :addr) (save :addr))
  (libc:lc-strtok_r s delim save))
