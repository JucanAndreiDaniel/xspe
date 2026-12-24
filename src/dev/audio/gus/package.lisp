;;;; package.lisp - the DEV.AUDIO.GUS package: the Gravis UltraSound's GF1 over the audio state's wavetable voices.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.gus
  (:use :cl :core :lib :dev :dev.bus.isa)
  (:export
    #:gus #:make-gus #:gus-reset #:gus-card #:gus-read #:gus-write #:gus-catch-up #:gus-line #:gus-next #:gus-take
    #:gus-wt #:gus-src #:gus-irqstatus #:gus-voices #:gus-rate #:gus-ram-size #:gus-refused))
