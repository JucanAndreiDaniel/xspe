;;;; bus.lisp - a card's place on the ISA bus: its I/O base, IRQ and DMA channels, chosen by the machine's options.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A card on the ISA bus decodes a range of I/O ports from its base (the
;;;; jumpers or the Plug and Play resources of the real card), drives an IRQ
;;;; line of the 8259 pair and asks the 8237s (dma.lisp) on its channels. The
;;;; machine's options choose them (QEMU's -device sb16,iobase=0x220,irq=5,
;;;; dma=1,dma16=5; src/run/cli.lisp's :device), and the machine's glue
;;;; (src/sys/q35/isa.lisp) asks each card present, by name, for its ports, its
;;;; line and its time. A card model knows nothing of the machine: its
;;;; functions take the bus's DMA pair, and give their IRQ line's level back.

(in-package :dev.bus.isa)

(defstruct (isa-card (:conc-name isa-card-))
  (present 0 :type u8)
  (iobase 0 :type u32)
  (irq 0 :type u32)
  (dma 0 :type u32)
  (dma16 0 :type u32))
