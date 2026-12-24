;;;; package.lisp - the OS.SYMBIAN package: Symbian OS 6.1's executive calls, over one board's hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.symbian
  (:use :cl :core :lib :isa.a32)
  (:export
    ;; the table of calls (svc.lisp)
    #:defsvc-decl #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg
    ;; what a board defines (hle.lisp)
    #:symbian-hw-exit #:symbian-hw-ticks #:symbian-hw-wait #:symbian-hw-uid #:symbian-hw-ram-size #:symbian-hw-width
    #:symbian-hw-height #:symbian-hw-fb #:symbian-hw-fb-format #:symbian-hw-flush #:symbian-hw-keys
    #:symbian-hw-read8 #:symbian-hw-audio-open #:symbian-hw-audio-write
    ;; what a board calls (hle.lisp)
    #:+thunk-base+ #:symbian-reset #:symbian-swi #:*symbian-calls* #:*heap-ptr*))

(in-package :os.symbian)

(defconstant +thunk-base+ #x0F000000)   ; 64 KiB Symbian HLE thunk area
