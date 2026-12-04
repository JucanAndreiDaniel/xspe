;;;; package.lisp - the SYS.HORIZON.IPC package: Horizon's IPC and its sessions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A request in a client's message buffer, parsed as the kernel parses its
;;;; HIPC part and as the system's service framework (sf) parses its CMIF
;;;; part, served by the object its session or domain names, and answered
;;;; over the request (src/sys/horizon/ipc/README.md). Sessions are objects
;;;; of the kernel's handle table (src/sys/horizon/kernel); the services'
;;;; interfaces come from ScarletNX's .swipc files (gen/ifaces.lisp, from
;;;; tools/swipcgen), their commands' bodies from DEFSERVICE forms in the
;;;; service area (src/sys/horizon/service).

(defpackage :sys.horizon.ipc
  (:use :cl :core :lib :isa.a64 :sys.horizon :sched :sys.horizon.kernel)
  (:export
    ;; the results (object.lisp)
    #:rc-sf-not-supported #:rc-sf-invalid-header-size #:rc-sf-invalid-in-header #:rc-sf-unknown-method
    #:rc-sf-invalid-in-objects #:rc-sf-target-not-found #:rc-hipc-out-of-domains #:rc-hipc-invalid-request
    #:rc-hipc-target-not-domain #:rc-hipc-object-not-found
    ;; objects, domains and sessions (object.lisp)
    #:ipc-reset #:services-reset #:services-tick #:ipc-say #:obj-new #:obj-ref #:obj-unref #:obj-freed #:obj-max #:session-new
    #:*obj-iface* #:*obj-data* #:*obj-refs* #:*obj-name*
    #:*ipc-todo* #:*ipc-unknown*
    ;; a request (hipc.lisp, cmif.lisp): what a service's body reads and writes
    #:ipc-request #:+msg-size+ #:+process-id+ #:*rq-tipc* #:*rq-raw* #:*rq-raw-size* #:*rq-ncopy* #:*rq-nbuf*
    #:buf-a #:buf-b #:buf-w #:buf-x #:buf-c #:raw-read #:out-put #:ipc-say-once #:ipc-bad-request
    ;; the interfaces (iface.lisp, gen/ifaces.lisp, dispatch.lisp)
    #:defipc-interface #:defservice #:iface-of #:service-iface #:iface-say-name #:+iface-count+
    ;; a service's other names and the fallbacks of its interfaces (iface.lisp, cmif.lisp)
    #:defipc-alias #:defipc-fallback #:ipc-stub-ok #:*rq-cmd*))
