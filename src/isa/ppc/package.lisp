;;;; package.lisp - the ISA.PPC package: the PPU (PowerPC 64 + VMX); exports the state contract other areas use.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.ppc
  (:use :cl :core)
  ;; its own RAISE and BRANCH-TO (util.lisp), not core's (docs/norm.md):
  ;; deprecated until converted
  (:shadow #:raise #:branch-to)
  (:export
    #:ppu #:make-ppu #:ppu-p #:copy-ppu #:ppu-gpr #:ppu-fpr #:ppu-vr #:ppu-cr #:ppu-lr #:ppu-ctr
    #:ppu-xer #:ppu-fpscr #:ppu-vscr #:ppu-pc #:ppu-npc #:ppu-reserve-addr #:ppu-reserve-valid
    #:ppu-reserve-data #:ppu-vrsave #:ppu-exc #:ppu-fpx #:lv2-syscall #:hle-trap #:ppu-execute #:ppu-decode
    #:ppu-step #:ppu-run #:ppu-assemble #:ppu-load-program))
