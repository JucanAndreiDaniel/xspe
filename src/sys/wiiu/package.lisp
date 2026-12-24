;;;; package.lisp - the SYS.WIIU package: tri-core Espresso, Latte MMIO, Cafe OS HLE and RPX/ELF loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.wiiu
  (:use :cl :core :lib :isa.ppc :os.cafe)
  (:export
    ;; machine state and clock (sched.lisp, loop.lisp)
    #:*core0* #:*core1* #:*core2* #:*core-id* #:cur-cpu
    #:*now* #:*insns* #:*frames* #:*cpi* #:*frame-limit* #:*insn-limit*
    #:*wiiu-stop* #:*exit-code* #:+cpu-hz+ #:+tb-ratio+ #:+frame-cycles+
    #:wiiu-select-core #:wiiu-clock-usec #:wiiu-reset #:wiiu-run
    ;; memory map (bus.lisp)
    #:+code-base+ #:+code-size+ #:+mem0-base+ #:+mem0-size+
    #:+mem1-base+ #:+mem1-size+ #:+mem2-base+ #:+mem2-size+
    #:+stage-base+ #:+stage-size+
    #:wiiu-read8 #:wiiu-read16 #:wiiu-read32 #:wiiu-write8 #:wiiu-write16 #:wiiu-write32
    #:wiiu-peek32 #:*wiiu-unmapped*
    ;; Latte / Hollywood MMIO & display (latte.lisp)
    #:*tv-fb-addr* #:*tv-fb-w* #:*tv-fb-h* #:*tv-fb-stride* #:*tv-fb-fmt* #:*tv-enabled*
    #:*drc-fb-addr* #:*drc-fb-w* #:*drc-fb-h* #:*drc-enabled*
    #:*gx2-swap-count* #:*gx2-flip-count* #:*vbl-count* #:*vpad-hold*
    #:latte-read32 #:latte-write32 #:hollywood-read32 #:hollywood-write32
    ;; picture (present.lisp)
    #:wiiu-size #:tv-pixel #:wiiu-frame-hash #:wiiu-show #:wiiu-frame #:*hash-every*
    ;; loader (loader.lisp)
    #:*wiiu-entry* #:*wiiu-image-kind* #:*wiiu-imports-bound*
    #:wiiu-load-bytes #:wiiu-load-file #:wiiu-boot))
