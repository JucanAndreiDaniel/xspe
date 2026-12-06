;;;; package.lisp - the SYS.A2600 package: the Atari 2600's hardware around its 6507 CPU.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.a2600
  (:use :cl :core :lib :isa.m6502)
  (:export
    ;; the machine and its clock (sched.lisp, loop.lisp)
    #:*cpu* #:*cycles* #:*insns* #:*frames* #:*frame-lines* #:*frame-done* #:*a2600-stop*
    #:*frame-limit* #:*insn-limit*
    #:a2600-power-on #:a2600-reset #:a2600-run #:a2600-clock-usec #:a2600-line #:frame-end
    #:+ntsc+ #:+pal+ #:*region*
    ;; memory (mem.lisp: the decode, the bus, the floating bus)
    #:m6502-bus-read8 #:m6502-bus-write8 #:m6502-bus-peek8 #:m6502-bus-idle #:*residue*
    ;; the cartridge (cart.lisp)
    #:cart-load #:*cart-kind* #:cart-say #:cart-entry #:+cart-base+
    #:+cart-none+ #:+cart-2k+ #:+cart-4k+ #:+cart-cv+ #:cart-kind-by-size #:cart-byte #:cart-peek
    #:cart-power-on #:cart-cv-read #:cart-cv-write
    ;; the mapper the command line tells: 0 a plain board by its size, 1 CommaVid
    #:*cart-mapper* #:+mapper-auto+ #:+mapper-cv+ #:*cart-ram* #:+cart-ram-cells+
    ;; the RIOT: RAM, ports, timer, the wires (riot.lisp)
    #:*riot-ram* #:*ora* #:*orb* #:*ddra* #:*ddrb* #:riot-ram-byte #:riot-power-on #:riot-tick
    #:*sw-reset* #:*sw-select* #:*sw-colour* #:*sw-difficulty-p0* #:*sw-difficulty-p1*
    #:read-pads #:switch-pad #:*ctrl-p0* #:*ctrl-p1* #:+ctrl-joy+ #:+ctrl-paddle+
    #:*joy-port* #:*paddle-trig* #:*paddle-pos* #:*fire-pin*
    ;; the TIA: the line, WSYNC, the frame's edges, the input ports (tia.lisp)
    #:*hclk* #:*tia-r* #:tia-read #:tia-write #:tia-tick #:tia-power-on
    #:*vsync* #:*wsync* #:*cclk* #:*latch0* #:*latch1* #:*inpt-charge*
    ;; the picture: the line's registers, the objects' positions, the frame (tia.lisp)
    #:*pix* #:*pf-lat* #:win-first #:win-height #:+win-w+ #:+win-h+ #:pal-byte
    ;; the frame in a window (show.lisp)
    #:a2600-show
    ;; the palette (pal.lisp)
    #:*pal-ntsc* #:*pal-pal*))
