;;;; package.lisp - the SYS.CAVE package: CAVE 1st-Generation 68000 arcade hardware.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.cave
  (:use :cl :core :lib :isa.m68k :dev.audio.msm6295)
  (:export
    #:*cpu* #:*insns* #:*frames* #:*frame-limit* #:*insn-limit*
    #:*cave-stop* #:*hash-every* #:*audio-on* #:*audio-samples* #:*audio-nonzero*
    #:cave-clock-usec #:cave-size #:cave-read8 #:cave-read16 #:cave-write8 #:cave-write16 #:cave-peek16
    #:cave-pixel #:cave-video-render #:cave-power-on #:cave-run #:cave-frame-hash #:cave-show
    #:rom-load #:rom-load-bytes))
