;;;; package.lisp - the OS.ULTRA package (nicknamed SYS.N64.LIBULTRA): N64 libultra OS and SDK HLE layer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.ultra
  (:nicknames :sys.n64.libultra)
  (:use :cl :core :isa.mips)
  (:export
    ;; Core hook macro, matcher, and runtime interface (compatible with sys.n64.libultra)
    #:defultra #:*libultra-sigs* #:*libultra-fns* #:define-libultra-matcher
    #:*ultra-entry* #:*ultra-ram* #:+ultra-word+ #:*ultra-at*
    #:ultra-step #:ultra-site-pending-p #:ultra-inline-site #:ultra-enter #:ultra-scan
    #:*ultra-extra* #:*ultra-calls* #:*ultra-sites* #:ultra-reset #:ultra-call-plan
    #:ultra-phys #:ultra-vtop #:ultra-decline #:ultra-charge
    ;; Symbol / service dispatch interface
    #:ultra-fnv32 #:ultra-find-by-hash #:ultra-bind-symbol #:ultra-unbind-symbol
    #:ultra-call-id #:ultra-call-hash #:ultra-os-reset
    ;; Board hardware hooks (wired by src/sys/n64/ultrahw.lisp)
    #:ultra-hw-io-read32 #:ultra-hw-io-write32 #:ultra-hw-mem-size #:ultra-hw-tv-type
    #:ultra-hw-rom-size #:ultra-hw-vi-clock #:ultra-hw-vi-field
    #:ultra-hw-pad-present #:ultra-hw-pad-buttons #:ultra-hw-pad-x #:ultra-hw-pad-y
    #:ultra-hw-pak-type #:ultra-hw-pak-read32 #:ultra-hw-pak-write32 #:ultra-hw-rumble
    #:ultra-hw-eeprom-size #:ultra-hw-eeprom-read #:ultra-hw-eeprom-write
    ;; OS event delivery and time helpers
    #:ultra-deliver-event #:ultra-update-time
    ;; Pure-IEEE math helpers shared by libc and gu
    #:ultra-sinf #:ultra-cosf #:ultra-sqrtf #:ultra-fabsf))
