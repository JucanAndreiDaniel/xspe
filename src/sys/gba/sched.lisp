;;;; sched.lisp - the GBA's clock, its event slots and interrupt bits, the cartridge's extent, the BIOS's last opcode.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The clock, the events and the interrupt controller are src/sys/gbads/
;;;; board.lisp's; this file names the GBA's. Time is counted in the CPU's
;;;; cycles (16.777216 MHz, params.lisp) in *CYCLES*: each access of the bus
;;;; adds its region's cycles (bus.lisp), so an instruction takes the cycles
;;;; of its fetch and of its loads and stores. The event slots: the LCD (a
;;;; line's horizontal blank, then its end, lcd.lisp), the four timers
;;;; (timers.lisp) and the sound's mixer and frame sequencer (apu.lisp);
;;;; cpu.lisp's BOARD-EVENT runs them.
;;;;
;;;; The interrupt controller (GBATEK "GBA Interrupt Control" *(unverified)*):
;;;; IME (04000208h, bit 0), IE (04000200h) and IF (04000202h, a 1 written
;;;; clears a bit). The bits: 0 VBlank, 1 HBlank, 2 VCount, 3-6 the timers, 7
;;;; the serial port, 8-11 the DMA channels, 12 the keypad, 13 the cartridge
;;;; (14 bits, base.lisp's +IRQ-MASK+). The CPU's IRQ line is IME and IE AND IF
;;;; not zero. Not described: the three cycles the line takes to rise after the
;;;; write or the event that lets an interrupt through ([SCARLETNX-AGB]
;;;; board.c): it rises at once.

(in-package :sys.gba)

;;; ---- the event slots (base.lisp's +EV-COUNT+ is 7) -----------------------------------------------------

(defconstant +ev-lcd+ 0)
(defconstant +ev-sound-mix+ 5)           ; the sound's mixer takes a sample
(defconstant +ev-sound-seq+ 6)           ; the sound's frame sequencer steps

;;; ---- the interrupts' bits -----------------------------------------------------------------------------------

(defconstant +irq-vblank+ 0)
(defconstant +irq-hblank+ 1)
(defconstant +irq-vcount+ 2)
(defconstant +irq-serial+ 7)
(defconstant +irq-dma0+ 8)
(defconstant +irq-keypad+ 12)
(defconstant +irq-cart+ 13)

;;; ---- the cartridge's image (cart.lisp loads it): its size ----------------------------------------------

(declaim (type u32 *rom-size*))
(defparameter *rom-size* 0)

;;; ---- the BIOS's last fetched opcode ---------------------------------------------------------------
;;; The BIOS can be read only by code in the BIOS; a read from anywhere else gives the opcode the BIOS
;;; fetched last, which is one of four when control leaves it ([SCARLETNX-AGB] board.h, from mGBA's
;;; test suite on the console): after the boot, after a software interrupt, in an interrupt's handler
;;; (the BIOS called it), after the handler's return through the BIOS. The HLE BIOS sets it.

(defconstant +bios-op-boot+ #xE129F000)
(defconstant +bios-op-swi+ #xE3A02004)
(defconstant +bios-op-irq+ #xE25EF004)
(defconstant +bios-op-irq-return+ #xE55EC002)

(declaim (type u32 *bios-op*))
(defparameter *bios-op* +bios-op-boot+)
