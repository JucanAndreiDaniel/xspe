;;;; package.lisp - the SYS.PS1.BIOS package: the PS1's BIOS, high-level emulated.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.ps1.bios
  (:use :cl :core :lib :isa.mips :isa.psxgpu :sys.ps1)
  ;; its own REG and SET-REG (the R3000A's GPRs for the HLE), not core's
  ;; register files (docs/norm.md): deprecated, to be converted
  (:shadow #:reg #:set-reg)
  (:export
    #:bios-boot #:bios-boot-exe #:*boot-path* #:*boot-path-len* #:*bios-log* #:*bios-unknown* #:*bios-calls*
    #:exception-summary))
