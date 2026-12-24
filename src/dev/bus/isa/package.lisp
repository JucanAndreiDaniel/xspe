;;;; package.lisp - the DEV.BUS.ISA package: the ISA bus of a PC: the 8237 DMA pair, its page registers, the cards' attach.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.bus.isa
  (:use :cl :core :lib :dev)
  (:export
    ;; the 8237 pair (dma.lisp)
    #:isadma #:make-isadma #:isadma-reset #:isadma-port-read #:isadma-port-write
    #:isadma-read #:isadma-write #:isadma-addr #:isadma-count #:isadma-masked #:isadma-mode #:isadma-auto
    #:isadma-set-dreq #:isadma-refused
    #:+isadma-tc+ #:+isadma-none+
    ;; a card's place on the bus (bus.lisp)
    #:isa-card #:make-isa-card #:isa-card-present #:isa-card-iobase #:isa-card-irq #:isa-card-dma
    #:isa-card-dma16))
