;;;; clocale.lisp - <clocale>: the program's locale, which is the system's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "clocale" (:clause "[clocale.syn]" :uses ("clocale"))
  (:namespace "std"
    (:class "lconv" (:clause "[clocale.syn]" :refused "system: the locale's formatting facts"))
    (:variable "LC_ALL" :int (:clause "[clocale.syn]" :refused "form: a macro"))
    (:variable "LC_COLLATE" :int (:clause "[clocale.syn]" :refused "form: a macro"))
    (:variable "LC_CTYPE" :int (:clause "[clocale.syn]" :refused "form: a macro"))
    (:variable "LC_MONETARY" :int (:clause "[clocale.syn]" :refused "form: a macro"))
    (:variable "LC_NUMERIC" :int (:clause "[clocale.syn]" :refused "form: a macro"))
    (:variable "LC_TIME" :int (:clause "[clocale.syn]" :refused "form: a macro"))
    (:function "setlocale" ((category :int) (locale (:ptr (:const :char)))) (:ptr :char)
      (:clause "[clocale.syn]" :refused "system: the program's locale"))
    (:function "localeconv" () (:ptr "lconv")
      (:clause "[clocale.syn]" :refused "system: the program's locale"))))
