;;;; package.lisp - the Zeebo machine package (sys.zeebo).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.zeebo
  (:use :cl :core :lib :isa.a32 :dev.video.fbpicture :os.brew)
  (:export
   ;; constants & memory map
   #:+cpu-hz+ #:+frame-hz+ #:+frame-ticks+
   #:+ram-size+ #:+vram-size+ #:+mmio-base+ #:+mmio-size+
   #:+vram-base+ #:+code-base+ #:+stack-top+ #:+stage-base+
   #:+screen-w+ #:+screen-h+
   ;; scheduler & state
   #:*cpu* #:*now* #:*next-event* #:*insns* #:*frames* #:*vblanks* #:*frame-done*
   #:*zeebo-stop* #:*exit-code* #:*frame-limit* #:*insn-limit* #:*hash-every*
   #:*unmapped-reads* #:*unmapped-writes*
   #:zeebo-clock-usec
   ;; hardware MMIO
   #:*mdp-ctrl* #:*mdp-fb-addr* #:*mdp-w* #:*mdp-h* #:*mdp-stride*
   #:*pad-state* #:*pad-stick* #:*audio-samples*
   #:*gles-clear-rgb565* #:*gles-draws*
   #:hw-reset #:hw-mmio-read32 #:hw-mmio-write32 #:hw-set-pad
   ;; bus
   #:bus-reset #:zb-read8 #:zb-read16 #:zb-read32 #:zb-write8 #:zb-write16 #:zb-write32 #:zb-peek32
   ;; display & presenter
   #:rgb565-to-rgb888 #:zeebo-size #:zeebo-pixel #:zeebo-latch #:zeebo-frame-hash #:zeebo-show #:zeebo-present-frame
   ;; loader
   #:*entry-pc* #:*image-fmt* #:*image-size*
   #:zeebo-load-staged #:zeebo-load-file
   ;; run loop
   #:zeebo-reset #:zeebo-boot #:zeebo-step #:zeebo-run-frame #:zeebo-run))
