;;;; package.lisp - the ISA.MAXWELL package: the Switch's GPU (GM20B) as its host sees it, as an ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.maxwell
  (:use :cl :core :lib :isa.mme)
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
    ;; the syncpoints and the channels' numbers (syncpt.lisp)
    #:+syncpt-ids+ #:+syncpt-first+ #:+channels+ #:+no-syncpt+ #:maxwell-syncpt-read #:maxwell-syncpt-max
    #:maxwell-syncpt-reached-p #:maxwell-syncpt-incr #:maxwell-syncpt-promise #:maxwell-channel-open
    #:+jobs+ #:+job-entries+ #:maxwell-reset #:maxwell-submit-begin
    #:maxwell-submit-entry #:maxwell-run #:maxwell-channel-close #:maxwell-method
    #:*maxwell-ticks* #:*mx-methods* #:*mx-unrun* #:*mx-jobs* #:*mx-unmapped* #:*mx-timeouts*
    #:*mx-skipped* #:*mx-words* #:*mx-njobs*
    #:mx-parked #:mx-sub-class #:mx-puller #:mx-read8 #:mx-write8 #:mx-read32 #:mx-write32
    ;; the engines' register files and their state (regs.lisp)
    #:+m3d-regs+ #:+m3d-shadow-regs+ #:+compute-regs+ #:+i2m-regs+ #:+twod-regs+ #:+dma-regs+ #:+mme-code-words+
    #:+mme-starts+ #:+mme-params+ #:mx-r3d #:mx-rcomp #:mx-ri2m #:mx-r2d #:mx-rdma #:mx-r3d-shadow #:mx-mme-code
    #:mx-mme-start #:mx-engines-reset #:mx-3d-reset #:*mx-past* #:*mx-noclass* #:*mx-refused*
    ;; the engines (m3d.lisp, compute.lisp, upload.lisp, dma.lisp, dispatch.lisp)
    #:mx-3d-method #:mx-compute-method #:mx-i2m-method #:mx-2d-method #:mx-dma-method #:mx-i2m-launch
    #:mx-i2m-data #:*mx-macros* #:*mx-dma-copies*))
