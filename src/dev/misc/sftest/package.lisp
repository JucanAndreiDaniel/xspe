;;;; package.lisp - the DEV.MISC.SFTEST package: SiFive Test Finisher (sifive,test0).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.misc.sftest
  (:use :cl :core :lib :dev)
  (:export
    #:+sftest-fail+ #:+sftest-pass+ #:+sftest-reset+
    #:+sftest-act-none+ #:+sftest-act-fail+ #:+sftest-act-pass+ #:+sftest-act-reset+
    #:sftest #:make-sftest #:sftest-reset #:sftest-read #:sftest-write
    #:sftest-halted-p #:sftest-action #:sftest-exit-code #:sftest-last-word))
