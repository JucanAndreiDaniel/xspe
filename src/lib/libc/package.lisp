;;;; package.lisp - LIBC: the C library's functions, declared once as ISO C says them.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :libc
  (:use :cl :core)
  (:export #:deflibc #:libc-choose #:libc-choice #:*libc-table*
           ;; the words of a body and the choices, which src/lib/libcxx's declarations say too
           #:*libc-choices* #:uc #:set-uc #:vset-uc #:to-uc #:char-of #:p+ #:p- #:p= #:null-ptr #:nullp
           #:inside-p #:place-get #:place-set #:allocate #:ret #:cc
           #:libc-size #:libc-int #:libc-uint #:libc-uchar #:libc-obj #:libc-str #:libc-place
           ;; the functions, where a binding makes them
           #:lc-memcpy #:lc-memccpy #:lc-memmove #:lc-strcpy #:lc-strncpy #:lc-strcat #:lc-strncat #:lc-memcmp
           #:lc-strcmp #:lc-strcoll #:lc-strncmp #:lc-strxfrm #:lc-memchr #:lc-strchr #:lc-strcspn
           #:lc-strpbrk #:lc-strrchr #:lc-strspn #:lc-strstr #:lc-memset #:lc-memset_explicit #:lc-strlen
           #:lc-strtok #:lc-strerror #:lc-strdup #:lc-strndup #:lc-strnlen #:lc-strtok_r #:lc-memmem
           #:lc-strcasecmp #:lc-strncasecmp #:lc-strcasestr #:lc-ffs))

(in-package :libc)
