;;;; clocale.lisp - <clocale>: the program's locale, which is the system's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [clocale.syn]: the names, signatures and macro list. NULL is <cstddef>'s macro.

(in-package :libcxx)

(defcxx "clocale" (:clause "[clocale.syn]" :uses ("clocale"))
  (:namespace "std"
    (:class "lconv" (:clause "[clocale.syn]" :refused "system: the locale's formatting facts"))
    (:function "setlocale" ((category :int) (locale (:ptr (:const :char)))) (:ptr :char)
      (:clause "[clocale.syn]" :refused "system: the program's locale"))
    (:function "localeconv" () (:ptr "lconv")
      (:clause "[clocale.syn]" :refused "system: the program's locale")))
  (:macro "LC_ALL" :constant (:clause "[clocale.syn]" :refused "system: the locale categories are libc's"))
  (:macro "LC_COLLATE" :constant (:clause "[clocale.syn]" :refused "system: the locale categories are libc's"))
  (:macro "LC_CTYPE" :constant (:clause "[clocale.syn]" :refused "system: the locale categories are libc's"))
  (:macro "LC_MONETARY" :constant (:clause "[clocale.syn]" :refused "system: the locale categories are libc's"))
  (:macro "LC_NUMERIC" :constant (:clause "[clocale.syn]" :refused "system: the locale categories are libc's"))
  (:macro "LC_TIME" :constant (:clause "[clocale.syn]" :refused "system: the locale categories are libc's")))
