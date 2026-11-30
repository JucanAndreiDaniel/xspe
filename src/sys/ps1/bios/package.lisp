;;;; package.lisp - the SYS.PS1.BIOS package: the PS1's BIOS, high-level emulated.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.ps1.bios
  (:use :cl :core :lib :isa.mips :isa.psxgpu :sys.ps1)
  (:export
    #:bios-boot #:bios-boot-exe #:*bios-log* #:*bios-unknown* #:*bios-calls*))
