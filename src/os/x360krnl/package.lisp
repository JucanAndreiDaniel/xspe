;;;; package.lisp - the OS.X360 package: the Xbox 360's kernel and XAM, over one board's hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.x360krnl
  (:use :cl :core :lib :isa.ppc)
  (:export
    ;; libraries and where a title finds the kernel's memory (consts.lisp)
    #:+lib-xboxkrnl+ #:+lib-xam+ #:+virt-heap-base+ #:+virt-heap-end+ #:+phys-alloc-base+ #:+hle-thunk-base+
    #:+hle-thunk-size+ #:+kdata-base+
    ;; the table of calls (svc.lisp)
    #:defsvc-decl #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg #:xkrnl-number #:+ord-ex-terminate-thread+
    ;; the memory manager (mm.lisp)
    #:x360-mm-reset #:x360-virt-alloc #:x360-virt-free #:x360-phys-alloc #:x360-phys-free #:x360-alloc-size
    #:*phys-used* #:*virt-used*
    ;; what a board defines (hle.lisp)
    #:x360-hw-exit #:x360-hw-delay #:x360-hw-clock-usec #:x360-hw-tb-hz #:x360-hw-phys-size #:x360-phys-translate
    #:x360-hw-mode-width #:x360-hw-mode-height #:x360-hw-mode-format #:x360-hw-set-mode #:x360-hw-swap
    #:x360-hw-pad
    ;; what a board calls (hle.lisp)
    #:krnl-reset #:krnl-thunk-addr #:krnl-export-data-addr #:krnl-dispatch #:*krnl-calls* #:*krnl-unknown-calls*
    #:*dbg-len* #:*dbg-buf*))
