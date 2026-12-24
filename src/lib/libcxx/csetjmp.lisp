;;;; csetjmp.lisp - <csetjmp>: setjmp and longjmp need the registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "csetjmp" (:clause "[csetjmp.syn]" :uses ("csetjmp"))
  (:namespace "std"
    (:class "jmp_buf" (:clause "[csetjmp.syn]" :refused "system: the saved registers"))
    (:function "setjmp" ((env "jmp_buf")) :int
      (:clause "[csetjmp.syn]" :refused "form: a macro that returns two times"))
    (:function "longjmp" ((env "jmp_buf") (val :int)) :void
      (:clause "[csetjmp.syn]" :refused "system: restore the saved registers"))))
