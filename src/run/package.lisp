;;;; package.lisp - the RUN package: what an emulator binary needs around a machine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :run
  (:use :cl :core :lib)
  (:export
    ;; the host interfaces (hosts.lisp)
    #:host-arg-byte #:host-arg-setting #:host-write-char #:host-real-usec #:host-sleep-usec #:host-exit-status
    #:host-stop-requested #:host-setting-given #:host-console-error #:*ref-console-error* #:*ref-host-settings* #:*ref-exit-status* #:*ref-stop-signal*
    #:host-pad-script-step #:host-control-read #:host-control-arg #:host-state-save #:host-state-load
    ;; the command line (cli.lisp)
    #:define-options #:arg-is #:arg-length #:arg-number #:arg-none #:arg-bad-number #:say-arg #:option-error
    ;; pacing to real time (pace.lisp)
    #:pace-reset #:pace-limit #:pace-wait #:pace-real-usec #:*pace-slack*
    ;; the machine interface (machine.lisp): options, hooks, the entry
    #:define-machine-options #:define-machine-entry #:parse-args #:usage #:run-main #:run-loop #:load-state
    #:*opt-image* #:*opt-headless* #:*opt-no-gpu* #:*opt-frames* #:*opt-insns* #:*opt-deterministic* #:*opt-log*
    #:*opt-control* #:*opt-peek* #:*opt-width* #:*opt-height* #:*opt-help*
    #:+run-go+ #:+run-exit+ #:+run-fault+ #:+run-stopped+
    #:machine-boot #:machine-open #:machine-frames #:machine-clock #:machine-insns #:machine-run
    #:machine-status #:machine-deterministic-p #:machine-trace #:machine-loaded #:machine-summary #:machine-peek #:machine-size
    #:machine-stall-dump
    #:machine-before-load #:machine-state-check #:machine-options-check
    #:ratio100 #:say-hundredths))
