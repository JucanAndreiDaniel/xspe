;;;; package.lisp - the SYS.TOAPLAN1 package: Toaplan 1 arcade board.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.toaplan1
  (:use :cl :core :lib :isa.m68k :isa.z80 :dev.audio.opl)
  (:export
    #:*cpu* #:*z80* #:*insns* #:*z80-insns* #:*frames* #:*frame-limit* #:*insn-limit*
    #:*tp1-stop* #:*hash-every* #:*audio-on* #:*audio-samples* #:*audio-nonzero*
    #:tp1-clock-usec #:tp1-size #:tp1-read8 #:tp1-read16 #:tp1-write8 #:tp1-write16 #:tp1-peek16
    #:tp1-pixel #:tp1-video-render #:tp1-power-on #:tp1-run #:tp1-frame-hash #:tp1-show
    #:rom-load #:rom-load-bytes))
