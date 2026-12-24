;;;; iostream.lisp - <iostream>: the eight standard stream objects, which the system's files back.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "iostream" (:clause "[iostream.objects]" :uses ("iostream" "ios" "streambuf" "istream" "ostream" "iosfwd"))
  (:namespace "std"
    (:variable "cin" "istream" (:clause "[narrow.stream.objects]"
             :refused "system: a standard stream over a file of the system"))
    (:variable "wcin" "wistream" (:clause "[wide.stream.objects]"
             :refused "system: a standard stream over a file of the system"))
    (:variable "cout" "ostream" (:clause "[narrow.stream.objects]"
             :refused "system: a standard stream over a file of the system"))
    (:variable "wcout" "wostream" (:clause "[wide.stream.objects]"
             :refused "system: a standard stream over a file of the system"))
    (:variable "cerr" "ostream" (:clause "[narrow.stream.objects]"
             :refused "system: a standard stream over a file of the system"))
    (:variable "wcerr" "wostream" (:clause "[wide.stream.objects]"
             :refused "system: a standard stream over a file of the system"))
    (:variable "clog" "ostream" (:clause "[narrow.stream.objects]"
             :refused "system: a standard stream over a file of the system"))
    (:variable "wclog" "wostream" (:clause "[wide.stream.objects]"
             :refused "system: a standard stream over a file of the system"))))
