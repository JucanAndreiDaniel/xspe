;;;; package.lisp - the DEV.VIDEO.BOCHS package: Bochs VBE Dispi linear framebuffer interface.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.video.bochs
  (:use :cl :core :lib :dev :dev.video.fb :dev.bus.pci)
  (:export
    #:+vbe-id0+ #:+vbe-id5+ #:+vbe-max-xres+ #:+vbe-max-yres+ #:+vbe-max-bpp+
    #:+vbe-en-enabled+ #:+vbe-en-getcaps+ #:+vbe-en-8bit-dac+ #:+vbe-en-lfb+ #:+vbe-en-noclear+
    #:bochs-vbe #:make-bochs-vbe #:bochs-vbe-reset #:bochs-vbe-set-vram
    #:bochs-dispi-read #:bochs-dispi-write
    #:bochs-io-read #:bochs-io-write
    #:bochs-mmio-read #:bochs-mmio-write
    #:bochs-pci-read #:bochs-pci-write #:bochs-vbe-cfg
    #:bochs-vbe-bank-offset #:bochs-vbe-lfb-addr))
