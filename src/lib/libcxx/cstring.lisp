;;;; cstring.lisp - <cstring>: the C library's functions in std: the same declarations (src/lib/libc).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cstring" (:clause "[cstring.syn]")
  (:namespace "std"
    (:using-c "memcpy" (:clause "[cstring.syn]"))
    (:using-c "memmove" (:clause "[cstring.syn]"))
    (:using-c "memset" (:clause "[cstring.syn]"))
    (:using-c "memcmp" (:clause "[cstring.syn]"))
    (:using-c "strlen" (:clause "[cstring.syn]"))
    (:using-c "strcmp" (:clause "[cstring.syn]"))))
