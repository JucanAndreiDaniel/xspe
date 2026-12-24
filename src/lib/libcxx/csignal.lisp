;;;; csignal.lisp - <csignal>: signals are the system's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [csignal.syn]: the names, signatures and macro list.

(in-package :libcxx)

(defcxx "csignal" (:clause "[csignal.syn]" :uses ("csignal"))
  (:namespace "std"
    (:alias "sig_atomic_t" (:clause "[csignal.syn]" :refused "atomics: a type that a signal handler can write"))
    (:function "signal" ((sig :int) (func (:ptr (:fn :void :int)))) (:ptr (:fn :void :int))
      (:clause "[csignal.syn]" :refused "system: set a signal handler"))
    (:function "raise" ((sig :int)) :int
      (:clause "[csignal.syn]" :refused "system: send a signal")))
  (:macro "SIG_DFL" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's"))
  (:macro "SIG_ERR" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's"))
  (:macro "SIG_IGN" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's"))
  (:macro "SIGABRT" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's"))
  (:macro "SIGFPE" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's"))
  (:macro "SIGILL" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's"))
  (:macro "SIGINT" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's"))
  (:macro "SIGSEGV" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's"))
  (:macro "SIGTERM" :constant (:clause "[csignal.syn]" :refused "system: the signals are the system's")))
