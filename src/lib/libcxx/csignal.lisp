;;;; csignal.lisp - <csignal>: signals are the system's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "csignal" (:clause "[csignal.syn]" :uses ("csignal"))
  (:namespace "std"
    (:class "sig_atomic_t" (:clause "[csignal.syn]" :refused "atomics: a type that a signal handler can write"))
    (:variable "SIG_DFL" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:variable "SIG_ERR" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:variable "SIG_IGN" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:variable "SIGABRT" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:variable "SIGFPE" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:variable "SIGILL" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:variable "SIGINT" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:variable "SIGSEGV" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:variable "SIGTERM" :int (:clause "[csignal.syn]" :refused "form: a macro"))
    (:function "signal" ((sig :int) (func (:ptr (:fn :void :int)))) (:ptr (:fn :void :int))
      (:clause "[csignal.syn]" :refused "system: set a signal handler"))
    (:function "raise" ((sig :int)) :int
      (:clause "[csignal.syn]" :refused "system: send a signal"))))
