;;;; package.lisp - the SYS.HORIZON.IPC package: Horizon's IPC, its sessions and its first services.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A request in a client's message buffer, parsed as the kernel parses its
;;;; HIPC part and as the system's service framework (sf) parses its CMIF
;;;; part, served by the object its session or domain names, and answered
;;;; over the request (src/sys/horizon/ipc/README.md). Sessions are objects
;;;; of the kernel's handle table (src/sys/horizon/kernel); the services'
;;;; interfaces come from ScarletNX's .swipc files (gen/ifaces.lisp, from
;;;; tools/swipcgen), their commands' bodies from DEFSERVICE forms.

(defpackage :sys.horizon.ipc
  (:use :cl :core :lib :isa.a64 :sys.horizon :sched :sys.horizon.kernel)
  (:export
    ;; the results (object.lisp)
    #:rc-sf-not-supported #:rc-sf-invalid-header-size #:rc-sf-invalid-in-header #:rc-sf-unknown-method
    #:rc-sf-invalid-in-objects #:rc-sf-target-not-found #:rc-hipc-out-of-domains #:rc-hipc-invalid-request
    #:rc-hipc-target-not-domain #:rc-hipc-object-not-found #:rc-sm-invalid-name #:rc-sm-not-registered
    #:rc-sm-not-allowed #:rc-set-language-out-of-range
    ;; objects, domains and sessions (object.lisp)
    #:ipc-reset #:obj-new #:obj-unref #:session-new #:*obj-iface* #:*ipc-todo* #:*ipc-unknown*
    ;; a request (hipc.lisp, cmif.lisp)
    #:ipc-request #:+msg-size+ #:+process-id+
    ;; the interfaces (iface.lisp, gen/ifaces.lisp, dispatch.lisp)
    #:defipc-interface #:defservice #:service-iface #:iface-say-name #:+iface-count+
    ;; the services' settings (set.lisp)
    #:*set-language*))
