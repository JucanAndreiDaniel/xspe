;;;; package.lisp - the OS.BREW package: BREW's interfaces, over one board's hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.brew
  (:use :cl :core :lib :isa.a32)
  (:export
    ;; addresses and class ids; the table of methods (svc.lisp); what a board defines and what it calls (hle.lisp)
    #:+brew-obj-base+ #:+brew-stub-base+ #:+ishell-ptr+ #:+idisplay-ptr+ #:+iheap-ptr+ #:+isound-ptr+ #:+igles-ptr+
   #:+clsid-display+ #:+clsid-heap+ #:+clsid-sound+ #:+clsid-gles+ #:defsvc-decl #:*svc-decls* #:svc-decl
   #:svc-decl-by-name #:svc-arg #:brew-hw-write32 #:brew-hw-write16 #:brew-hw-fb #:brew-hw-width #:brew-hw-height
   #:brew-hw-stride #:brew-hw-ram-size #:brew-hw-clock-usec #:brew-hw-exit #:brew-hw-present #:brew-hw-frames
   #:brew-hw-audio-write #:brew-hw-clear-rgb565 #:brew-hw-set-clear-rgb565 #:brew-hw-drew #:*brew-heap*
   #:*brew-class-id* #:*brew-calls*
   #:brew-reset #:brew-install-tables #:brew-svc #:emit-trampoline #:+heap-init+))

(in-package :os.brew)

;; where the interfaces are in the program's memory, and their AEECLSID identifiers
(defconstant +brew-obj-base+  #x01F00000)    ; In-memory BREW interface instances & vtables
(defconstant +brew-stub-base+ #x01F10000)    ; ARM trampoline stubs (SWI #imm; BX LR)
(defconstant +ishell-ptr+   #x01F00000)
(defconstant +idisplay-ptr+ #x01F00100)
(defconstant +iheap-ptr+    #x01F00200)
(defconstant +isound-ptr+   #x01F00300)
(defconstant +igles-ptr+    #x01F00400)
(defconstant +clsid-display+ #x01001001)
(defconstant +clsid-heap+    #x01001002)
(defconstant +clsid-sound+   #x01001003)
(defconstant +clsid-gles+    #x01001004)
