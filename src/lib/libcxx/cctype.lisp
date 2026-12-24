;;;; cctype.lisp - <cctype>: libc declares none of <ctype.h>.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cctype" (:clause "[cctype.syn]" :uses ())
  (:namespace "std"
    (:function "isalnum" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isalnum"))
    (:function "isalpha" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isalpha"))
    (:function "isblank" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isblank"))
    (:function "iscntrl" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no iscntrl"))
    (:function "isdigit" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isdigit"))
    (:function "isgraph" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isgraph"))
    (:function "islower" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no islower"))
    (:function "isprint" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isprint"))
    (:function "ispunct" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no ispunct"))
    (:function "isspace" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isspace"))
    (:function "isupper" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isupper"))
    (:function "isxdigit" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no isxdigit"))
    (:function "tolower" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no tolower"))
    (:function "toupper" ((a0 :int)) :int
      (:clause "[cctype.syn]" :refused "libc declares no toupper"))
    ))
