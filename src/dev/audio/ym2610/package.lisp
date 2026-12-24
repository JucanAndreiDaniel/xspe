;;;; package.lisp - the DEV.AUDIO.YM2610 package: Yamaha YM2610 (OPNB) FM + SSG + ADPCM-A/B.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.ym2610
  (:use :cl :core :dev.audio.ay8910 :dev.audio.fm)
  (:export
    #:*opnb-regs-a* #:*opnb-regs-b* #:*opnb-addr-a* #:*opnb-addr-b*
    #:*opnb-status0* #:*opnb-status1* #:*opnb-writes*
    #:*opnb-out-l* #:*opnb-out-r*
    ;; ROM read callbacks (redefinable by machines)
    #:ym2610-adpcma-read #:ym2610-adpcmb-read
    ;; 4-port host interface & synthesis
    #:ym2610-reset #:ym2610-read #:ym2610-write
    #:ym2610-irq-p #:ym2610-step #:ym2610-sample-l #:ym2610-sample-r
    #:ym2610-ssg))
