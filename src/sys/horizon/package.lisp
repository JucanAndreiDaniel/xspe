;;;; package.lisp - the SYS.HORIZON package: what the Switch's machines share of Horizon.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Horizon, the Switch's operating system (src/sys/horizon/README.md): the
;;;; loader of its executables (NSO, NRO, NPDM, MOD0, LZ4, the dynamic
;;;; relocations) and, in an HLE area to come, its kernel, SVCs, IPC and
;;;; services. A machine's differences are its params.lisp
;;;; (XSPE_HORIZON_PARAMS), loaded after this file.

(defpackage :sys.horizon
  (:use :cl :core :lib :isa.a64)
  (:export
    ;; the machine's parameters (params.lisp)
    #:+aspace-bits+ #:+code-base+ #:+code-end+ #:+stack-size-default+ #:+max-modules+ #:+tls-base+ #:+shm-base+ #:+hook-base+ #:+alloc-lo+ #:+alloc-hi+
    #:+npad-max+ #:+npad-hotplug+ #:*hotplug* #:+am-events+ #:+npad-entries+ #:+nv-fds+ #:+nv-ctrl-slots+ #:+nv-fd-events+ #:+ev-requests+ #:+ev-am+
    #:+ev-hid+ #:+ev-nv-ctrl+ #:+ev-nv-fd+ #:+ev-devices+ #:+event-max+
    ;; the wide space (loader/lz4.lisp)
    #:wr8 #:wr32 #:wr64 #:ww8 #:ww32 #:ww64 #:lz4-decode
    ;; two views of the same pages of the wide space (alias.lisp)
    #:host-wmem-alias #:host-wmem-unalias
    ;; the module table (loader/nso.lisp, nro.lisp, mod0.lisp)
    #:*mod-count* #:*mod-base* #:*mod-size* #:*mod-text* #:*mod-text-size* #:*mod-ro* #:*mod-ro-size*
    #:*mod-data* #:*mod-data-size* #:*mod-bss* #:*mod-mod0* #:*mod-dynamic* #:*mod-bss-start* #:*mod-bss-end*
    #:*mod-eh-start* #:*mod-eh-end* #:*mod-symtab* #:*mod-strtab* #:*mod-strsz* #:*mod-nsyms* #:*mod-name*
    #:*mod-namelen* #:+sym-size+ #:*mod-kind* #:+mod-nso+ #:+mod-nro+ #:*mod-next* #:module-reset
    #:nso-load #:nro-load #:mod0-read
    ;; NPDM (loader/npdm.lisp)
    #:npdm-read #:npdm-default #:*npdm-is64* #:*npdm-aspace* #:*npdm-prio* #:*npdm-core* #:*npdm-stack*
    #:*npdm-title* #:*npdm-name*
    ;; relocations (loader/relocate.lisp)
    #:relocate-all #:symbol-find #:*rel-relative* #:*rel-abs* #:*rel-glob* #:*rel-jump* #:*rel-relr*
    #:*rel-unresolved* #:*rel-unknown* #:+r-relative+ #:+r-abs64+ #:+r-glob-dat+ #:+r-jump-slot+
    ;; programs (loader/program.lisp)
    #:program-load-nro #:program-load-exefs #:*program-entry*
    ;; the SVC table (svcdef.lisp, <build>/gen/svc.lisp, svc.lisp)
    #:defsvc-types #:defsvc-decl #:*svc-types* #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg
    #:svc-say-name #:svc-known-p #:svc-stub-p #:+svc-count+
    ;; a binary's launch on the kernel and its run, in a build with the kernel (kernel/boot.lisp)
    #:horizon-boot #:horizon-run #:horizon-clock #:*horizon-ran*))
