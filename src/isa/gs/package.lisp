;;;; package.lisp - the ISA.GS package: the PS2's Graphics Synthesizer, its registers as an ISA, GIF packets, local memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.gs
  (:use :cl :core)
  (:export
    ;; the machine (state.lisp)
    #:gsm #:make-gsm #:gsm-mem #:gsm-reg #:gsm-priv #:gsm-gfx #:gsm-csr #:gsm-imr #:gsm-draws #:gsm-pixels
    #:gsm-prims #:gsm-xfers #:gsm-events #:gsm-unknown #:gs-reset #:gsf #:+gs-words+
    #:+psmct32+ #:+psmct24+ #:+psmct16+ #:+psmct16s+ #:+psmt8+ #:+psmt4+ #:+psmt8h+ #:+psmt4hl+
    #:+psmt4hh+ #:+psmz32+ #:+psmz24+ #:+psmz16+ #:+psmz16s+
    ;; local memory (lmem.lisp)
    #:gs-addr32 #:gs-addr16 #:gs-addr8 #:gs-addr4 #:gs-read-pixel #:gs-write-pixel #:gs-psm-bits
    #:gs-mem-read8 #:gs-mem-write8 #:gs-color32
    ;; registers (regs.lisp): the ISA
    #:defgsreg #:gs-write #:gs-reg-name #:gs-reg-addresses #:gs-reg-fields
    ;; drawing (draw.lisp)
    #:gs-kick #:gs-draw-prim
    ;; transfers (xfer.lisp)
    #:gs-hwreg #:gs-xfer-read
    ;; GIF packets (gif.lisp)
    #:gif #:make-gif #:gif-qword #:gif-reset #:gif-idle-p #:gif-eop #:gif-tags
    ;; privileged registers, the display (priv.lisp)
    #:gs-priv-write #:gs-priv-read #:gs-vsync #:gs-interrupt-p #:gs-display-size #:gs-display-pixel
    #:+gs-csr-signal+ #:+gs-csr-finish+ #:+gs-csr-vsint+))
