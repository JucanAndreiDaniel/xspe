;;;; package.lisp - the SYS.PS3.LV2 package: the HLE firmware: LV2 syscalls and the sce libraries.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.ps3.lv2
  (:use :cl :core :isa.ppc :isa.rsx :sched)
  ;; from the file formats: SHA-1 (NIDs) and guest structs, exported again below
  (:import-from :lib #:sha1-bytes #:string-octets #:sha1-hex
                #:define-guest-struct #:guest-ref #:guest-set #:guest-offset #:guest-sizeof
                ;; the platform's pads and audio sink
                #:host-pad-state #:host-pad-axes #:host-audio-block #:host-audio-period
                #:*ref-audio-blocks* #:*ref-audio-periods* #:*ref-audio-sum*)
  (:export
    #:defhle #:defhle-todo #:deflv2 #:deflv2-todo #:call-hle #:call-lv2 #:hle-call #:hle-call-index
    #:nid #:hle-module #:hle-index #:hle-trap-word #:hle-trap-index
    ;; what the loader binds and boots with
    #:hle-resolve #:hle-find-module #:hle-install-thunks #:hle-bind-unknown
    #:hle-opd-address #:hle-thunk-address #:hle-reset #:hle-init-main-thread
    #:hle-state-before-load #:hle-state-after-load #:define-lv2-state
    #:arena-alloc #:*stack-arena* #:*hle-stop*
    ;; the run loop and the loader: audio periods, the game's PARAM.SFO
    #:audio-update #:hle-set-game-sfo #:hle-set-game-dir #:*process-sdk-version*
    ;; PRX modules (prx.lisp): the table the loader fills (src/sys/ps3/loader/prx.lisp)
    #:prx-load-image #:prx-arena-place #:*prx-arena* #:*prx-seg* #:prx-seg-max #:*prx-toc*
    #:*prx-exports* #:*prx-exports-end* #:*prx-imports* #:*prx-imports-end* #:*prx-start* #:*prx-stop*
    #:*prx-main-imports* #:*prx-main-imports-end* #:prx-lib-next #:prx-link-started-into
    #:prx-attr-management #:prx-nid-module-start #:prx-nid-module-stop
    #:cell_ok #:cell_enomem #:cell_prx_error_unsupported_prx_type #:cell_prx_error_unsupported_elf_type
    #:cell_prx_error_unsupported_relocation_type
    ;; the disc (/dev_bdvd), defined over the boot image by the loader
    #:disc-lookup #:disc-read #:*disc-lba* #:*disc-size* #:*disc-dir* #:disc-none #:disc-not-found
    ;; the scheduler
    #:watch-start #:watch-check #:sched-usec #:time-start #:time-flip-line #:*time-log* #:*time-ppu* #:*time-spu* #:*time-plat* #:sched-run #:sched-current-cpu #:ppu-copy-state #:sched-report #:lv2-stall-report #:lv2-stall-pending #:*sched-until* #:*sched-profile* #:sched-profile-report #:hle-write-calls #:clock-now #:*sched-stop* #:*sched-insn* #:*sched-log* #:*sched-quantum* #:*clock-ipus* #:*thr-created*
    #:sched-stop-max-steps #:sched-stop-exception #:sched-stop-hle-todo #:sched-stop-hle-unknown
    #:sched-stop-syscall-todo #:sched-stop-syscall-unknown #:sched-stop-exit #:sched-stop-deadlock
    #:define-guest-struct #:guest-ref #:guest-set #:guest-offset #:guest-sizeof
    ;; the RSX's driver (gcmsys.lisp): what the scheduler calls
    #:*gcm-rsx* #:gcm-service #:gcm-vblank #:gcm-next-handler #:*gcm-handler-arg* #:*gcm-trace*))
