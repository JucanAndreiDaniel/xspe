;;;; package.lisp - the SYS.NEOGEO package: 68000, Z80, LSPC2 video, memory map and cartridge loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.neogeo
  (:use :cl :core :lib :isa.m68k :isa.z80 :dev.audio.ay8910 :dev.audio.ym2610)
  (:export
    ;; clocks, CPUs and run state (sched.lisp, loop.lisp)
    #:*cpu* #:*z80* #:*now* #:*insns* #:*z80-insns* #:*frames* #:*ng-stop*
    #:*frame-limit* #:*insn-limit* #:*vline* #:*unmapped* #:*watchdog-kicks* #:*aes-mode*
    #:neogeo-clock-usec #:neogeo-power-on #:neogeo-step #:neogeo-run
    ;; memory regions (sched.lisp)
    #:+prom+ #:+bios+ #:+ram+ #:+sram+ #:+memcard+ #:+palram+ #:+vram+
    #:+zram+ #:+mrom+ #:+srom+ #:+crom+ #:+screen+
    #:*prom-size* #:*bios-size* #:*srom-size* #:*crom-size* #:*mrom-size* #:*adpcma-size* #:*adpcmb-size*
    ;; sound (audio.lisp)
    #:*audio-on* #:*audio-samples* #:*audio-nonzero*
    ;; cartridge and ROM loaders (cart.lisp)
    #:cart-load #:bios-load #:srom-load #:crom-load #:mrom-load
    ;; bus and devices (mem.lisp, lspc.lisp, z80bus.lisp)
    #:ng-read8 #:ng-read16 #:ng-write8 #:ng-write16 #:ng-peek16
    #:pad-set #:*sound-cmd* #:*sound-reply*
    ;; picture (present.lisp)
    #:neogeo-size #:screen-pixel #:neogeo-frame-hash #:neogeo-show #:*hash-every*))
