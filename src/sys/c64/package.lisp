;;;; package.lisp - the SYS.C64 package: MOS 6510, PLA banking, VIC-II, CIA1/CIA2, the SID's sound, PRG loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.c64
  (:use :cl :core :lib :isa.m6502 :dev.audio.sid)
  (:export
    ;; CPU, clocks and run state (sched.lisp, loop.lisp)
    #:*cpu* #:*cycles* #:*insns* #:*frames* #:*c64-stop* #:*frame-limit* #:*insn-limit*
    #:*raster-line* #:*prg-entry*
    #:c64-clock-usec #:c64-power-on #:c64-step #:c64-run
    ;; memory regions (sched.lisp)
    #:+ram+ #:+cram+ #:+basic+ #:+kernal+ #:+chargen+ #:+screen+
    #:*basic-size* #:*kernal-size* #:*chargen-size*
    ;; bus, PLA and peripherals (mem.lisp, vic.lisp, cia.lisp)
    #:c64-read8 #:c64-write8 #:c64-peek8 #:c64-pla-bits #:c64-joy-set
    ;; loaders (prg.lisp)
    #:prg-load #:prg-load-bytes #:basic-load #:kernal-load #:chargen-load
    ;; sound (audio.lisp)
    #:*audio-on* #:*audio-samples* #:*audio-nonzero*
    ;; picture (present.lisp)
    #:c64-size #:screen-pixel #:c64-frame-hash #:c64-show #:*hash-every*))
