;;;; csetjmp.lisp - <csetjmp>: setjmp and longjmp need the registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [csetjmp.syn]: the names and signatures.

(in-package :libcxx)

(defcxx "csetjmp" (:clause "[csetjmp.syn]" :uses ("csetjmp"))
  (:namespace "std"
    (:alias "jmp_buf" (:clause "[csetjmp.syn]" :refused "system: the saved registers"))
    (:function "longjmp" ((env "jmp_buf") (val :int)) :void
      (:clause "[csetjmp.syn]" :noreturn t :refused "system: restore the saved registers")))
  (:macro "setjmp" (env) (:clause "[csetjmp.syn]" :refused "system: the saved registers")))
