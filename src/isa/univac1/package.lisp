;;;; package.lisp - the ISA.UNIVAC1 package: the UNIVAC I, the decimal computer of 1951.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.univac1
  (:use :cl :core)
  (:export
    ;; the state (state.lisp)
    #:univac #:make-univac #:univac-p #:univac-ra #:univac-rx #:univac-rl #:univac-rf #:univac-rv
    #:univac-ry #:univac-ri #:univac-ro #:univac-cr #:univac-cc #:univac-half #:univac-ovf #:univac-ovfetch
    #:univac-exc #:univac-bad #:univac-sys-mode
    #:univac-bp-mask #:univac-bp-comma #:univac-sw-q-mode #:univac-sw-t-mode
    #:univac-sw-ovf-stop #:univac-sw-check-stop #:univac-sw-one-op
    #:univac-kbd-buf #:univac-kbd-hd #:univac-kbd-tl #:univac-prt-buf #:univac-prt-len
    #:univac-tape-mounted #:univac-tape-interlock #:univac-tape-pos #:univac-tape-len
    #:univac-tape-density #:univac-tape-dir
    #:+exc-none+ #:+exc-illegal+ #:+exc-stop+ #:+exc-overflow-stop+ #:+exc-alpha+ #:+exc-tank+
    #:+exc-shift+ #:+exc-tape+ #:+exc-console+ #:+exc-breakpoint+ #:+exc-tape-error+
    #:+exc-check+ #:+exc-one-op+
    ;; characters and words (word.lisp)
    #:u1-code #:u1-char #:u1-word-codes #:u1-get #:u1-put #:u1-print-char #:u1-check-bit
    ;; Supervisory Control & Uniservo tape channels (sys.lisp)
    #:+u1-tape-units+ #:+u1-tape-max-blocks+ #:+u1-block-chars+ #:*u1-tape-store*
    #:u1-tape-get-char #:u1-tape-put-char #:u1-tape-unit #:u1-tape-mount #:u1-tape-unmount
    #:u1-tape-clear-interlock #:u1-set-console #:u1-kbd-feed #:u1-bp-hit-p
    #:u1-check-word-parity #:univac1-continue #:univac1-reset-sys
    ;; the guest role (exec.lisp)
    #:univac1-decode #:univac1-step #:univac1-run #:univac1-reset))
