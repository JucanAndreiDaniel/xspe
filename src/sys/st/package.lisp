;;;; package.lisp - the SYS.ST package: MC68000, ST Shifter, MC68901 MFP, YM2149 PSG's sound, GEMDOS PRG loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.st
  (:use :cl :core :lib :isa.m68k :dev.audio.ay8910)
  (:export
    ;; CPU, clocks and run state (sched.lisp, loop.lisp)
    #:*cpu* #:*cycles* #:*insns* #:*frames* #:*st-stop* #:*frame-limit* #:*insn-limit*
    #:*scanline* #:*ram-size* #:*rom-size* #:*rom-base* #:*prg-entry* #:*prg-basepage*
    #:*mmu-memconf* #:*bus-errors* #:*unmapped*
    #:st-clock-usec #:st-power-on #:st-step #:st-run #:st-cycles
    ;; memory regions (sched.lisp)
    #:+ram+ #:+ram-max+ #:+rom+ #:+rom-max+ #:+screen+ #:+prg-load-base+
    ;; Shifter, MFP, YM2149 and bus (shifter.lisp, mfp.lisp, ym2149.lisp, mem.lisp)
    #:*vid-base* #:*vid-mode* #:*vid-sync* #:*vid-palette*
    #:shifter-read8 #:shifter-write8 #:shifter-read16 #:shifter-write16 #:shifter-rgb
    #:mfp-read8 #:mfp-write8 #:mfp-timer-b-pulse #:*mfp-regs*
    #:ym-read8 #:ym-write8
    ;; sound (audio.lisp)
    #:*audio-on* #:*audio-samples* #:*audio-nonzero*
    #:st-read8 #:st-read16 #:st-write8 #:st-write16 #:st-peek8 #:st-peek16
    ;; loaders (prg.lisp)
    #:prg-load #:prg-load-bytes #:tos-load #:tos-load-bytes
    ;; picture (present.lisp)
    #:st-size #:screen-pixel #:st-frame-hash #:st-show #:*hash-every*))
