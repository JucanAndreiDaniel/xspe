;;;; package.lisp - the RUN package: what an emulator binary needs around a machine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :run
  (:use :cl :core)
  (:export
    ;; the host interfaces (hosts.lisp)
    #:host-arg-byte #:host-arg-setting #:host-write-char #:host-real-usec #:host-sleep-usec #:host-exit-status
    #:*ref-host-settings* #:*ref-exit-status*
    #:host-pad-script-step #:host-control-read #:host-control-arg #:host-state-save #:host-state-load
    ;; the command line (cli.lisp)
    #:define-options #:arg-is #:arg-length #:arg-number #:arg-none #:arg-bad-number #:say-arg
    ;; pacing to real time (pace.lisp)
    #:pace-reset #:pace-limit #:pace-wait #:pace-real-usec #:*pace-slack*))
