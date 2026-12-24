;;;; package.lisp - the OS.TOWNSOS package: Towns OS / Phar Lap and TBIOS services, over one board's hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.townsos
  (:use :cl :core :lib :isa.i386)
  (:export
    ;; the trap page; the table of services (svc.lisp); what a board defines and what it calls (hle.lisp)
    #:+trap-base+ #:+trap-count+ #:defsvc-decl #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg
   #:towns-hw-phys-write #:towns-hw-read #:towns-hw-putc #:towns-hw-exit #:towns-hw-count-int #:towns-hw-frames
   #:towns-hw-frame-hz #:towns-hw-screen-width #:towns-hw-screen-height #:towns-hw-vram-base #:towns-hw-sprite-base
   #:towns-hw-present #:towns-hw-pads #:*heap-ptr* #:*gdt-base* #:*idt-base* #:dos-reset #:dos-setup-pmode
   #:dos-handle-int))

(in-package :os.townsos)

;; the IDT's gates point into this page: a board's run loop sends a fetch there to DOS-HANDLE-INT
(defconstant +trap-base+   #xFFFE0000)
(defconstant +trap-count+  256)
