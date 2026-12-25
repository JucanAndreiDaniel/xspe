;;;; package.lisp - the DEV.BUS.I440FX package: Intel 440FX PMC (82441FX) and PIIX3 ISA bridge (82371SB).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.bus.i440fx
  (:use :cl :core :lib :dev :dev.bus.pci)
  (:export
    ;; PAM routing flags
    #:+pam-pci+ #:+pam-ram-r+ #:+pam-ram-w+ #:+pam-ram-rw+
    ;; 82441FX PMC
    #:i440fx-pmc #:make-i440fx-pmc #:i440fx-pmc-reset
    #:pmc-cfg-read #:pmc-cfg-write #:i440fx-pmc-cfg
    #:pmc-pam-byte #:pmc-pam-decode #:pmc-dram-top #:pmc-set-ram-mb
    #:pmc-smram-byte #:pmc-smram-enabled-p #:pmc-smram-open-p #:pmc-smram-closed-p #:pmc-smram-locked-p
    ;; 82371SB PIIX3 PCI-to-ISA Bridge
    #:piix3-isa #:make-piix3-isa #:piix3-isa-reset
    #:piix3-cfg-read #:piix3-cfg-write #:piix3-isa-cfg
    #:piix3-elcr-read #:piix3-elcr-write #:piix3-irq-level-p
    #:piix3-pirq-irq #:piix3-slot-pirq))
