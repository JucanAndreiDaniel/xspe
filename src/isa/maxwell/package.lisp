;;;; package.lisp - the ISA.MAXWELL package: the Switch's GPU (GM20B) as its host sees it, as an ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.maxwell
  (:use :cl :core :lib)
  (:export
    ;; the host interface (host.lisp)
    #:gpfifo-addr #:gpfifo-size #:gpfifo-sync #:pb-header #:pb-header-method #:pb-header-subchannel
    #:pb-header-count #:pb-header-mode #:+pb-increasing+ #:+pb-non-increasing+ #:+pb-inline+ #:+pb-increase-once+
    #:+subchannels+ #:+class-fermi-twod-a+ #:+class-maxwell-b+ #:+class-kepler-compute-b+
    #:+class-kepler-inline-to-memory-b+ #:+class-maxwell-dma-copy-a+ #:+puller-methods+
    ;; the GPU's address space (mmu.lisp)
    #:+gmmu-va-bits+ #:+gmmu-page+ #:+gmmu-kind-pitch+ #:+gmmu-runs+ #:gmmu-reset #:gmmu-map #:gmmu-unmap
    #:gmmu-set-kind #:gmmu-translate #:gmmu-kind #:*gmmu-n* #:*gmmu-full*
    ;; the puller (puller.lisp)
    #:+channels+ #:+jobs+ #:+job-entries+ #:+syncpt-ids+ #:+no-syncpt+ #:maxwell-reset #:maxwell-submit-begin
    #:maxwell-submit-entry #:maxwell-run #:maxwell-channel-close #:maxwell-method #:maxwell-syncpt-read
    #:maxwell-syncpt-incr #:*maxwell-ticks* #:*mx-methods* #:*mx-unrun* #:*mx-jobs* #:*mx-unmapped* #:*mx-timeouts*
    #:*mx-skipped* #:*mx-words*
    #:mx-parked #:mx-sub-class #:mx-puller))
