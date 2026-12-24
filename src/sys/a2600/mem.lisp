;;;; mem.lisp - the Atari 2600's memory map: the 6507's bus cycles, the 13-bit decode and the floating bus.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The functions of src/isa/m6502/bus.lisp (the XSPE_M6502_BUS switch) are
;;;; defined again here, as src/isa/mips/bus.lisp's are for the N64:
;;;;
;;;;   (m6502-bus-read8 a)      a read cycle at bus address A -> the byte
;;;;   (m6502-bus-write8 a v)   a write cycle
;;;;
;;;; one call per cycle, in the order the 6507 makes them, the dummy cycles of
;;;; the indexed and read-modify-write modes included. The program times itself
;;;; against the TIA by writing and reading these addresses cycle by cycle
;;;; (README.md), which is the race this machine describes. The instruction
;;;; word's read-ahead (exec.lisp's M6502-PEEK) and the core's internal cycles
;;;; come here too, with no cycle and no effect.
;;;;
;;;; The order in a cycle: a write is taken "when the 02 clock goes from high to
;;;; low", the end of the CPU cycle, so the TIA's three colour clocks and the
;;;; RIOT's clock run before the access [SPG TIA 1A 1; VCSFACTS tia.md].
;;;;
;;;; The decode [VCSFACTS bus.md; 2K6SPECS "Memory mirrors"]: the console
;;;; selects a chip with three lines,
;;;;
;;;;   A12 1                      the cartridge (its window $1000-$1FFF; a 2 KiB
;;;;                              board leaves A11 unconnected, cart.lisp)
;;;;   A12 0, A7 0                the TIA (A0 to A5 for a write, A0 to A3 for a read)
;;;;   A12 0, A7 1, A9 0          the RIOT's RAM
;;;;   A12 0, A7 1, A9 1          the RIOT's ports and timer
;;;;
;;;; and nothing decodes A8, A10 or A11 below $1000, so every mirror the chips
;;;; list comes from the decode itself: the TIA's registers again at $0100, the
;;;; RAM's at $0180 (the stack page), the RIOT's registers at $0380, and the
;;;; whole pattern again every $0400. The 6507 drops A13 to A15 (src/isa/m6502,
;;; model mos6507: BUS-ADDRESS wraps the address to 13 bits), so a function
;;; here gets a 13-bit address.
;;;;
;;;; The floating bus: no line of it has a pull-up, so each keeps the last byte
;;; driven onto it, and the TIA drives only some lines [VCSFACTS bus.md]. The
;;; residue is what a read sees on the lines the selected chip does not drive,
;;; and the byte a write puts on them. A read of a TIA collision register or
;;; input port comes back as the register's bits over the byte before it: the
;;; suite's checks are the examples (lda $70 with no collision reads $30, lda
;;; $3C with the fire button up reads $BC). No source gives the residue's
;;; power-on value: $00 (a choice).

(in-package :sys.a2600)

(declaim (type u8 *residue*))
(defparameter *residue* 0)

;;; ---- one cycle ----------------------------------------------------------------------------------------

(defun a2600-cycle ()
  "one CPU cycle: the TIA's three colour clocks, then the RIOT's clock, both before the access.
   The cycle is counted first, so the devices' work in the cycle is the cycle's own. At the line's
   colour clock 0 WSYNC's latch clears and the CPU's RDY rises: the read it held goes through next
   [SPG TIA 1A 2.D; MCS6500 'Ready (RDY)'; VCSFACTS bus.md]"
  (setq *cycles* (wrap 64 (+ *cycles* 1)))
  (tia-tick) (tia-tick) (tia-tick)
  (riot-tick)
  (when (and (/= *wsync* 0) (= *hclk* 0))
    (setq *wsync* 0)
    (setf (m6502-rdy *cpu*) 1))
  nil)

;;; ---- the decode --------------------------------------------------------------------------------------

(defun write-seen (a v)
  "what follows a write of V at A: the cartridge sees it, and the byte that the CPU drove on the data lines is the residue"
  (declare (type u16 a) (type u8 v))
  (cart-snoop-bus a v 1)
  (setq *residue* v)
  nil)

;; the three lines that select a chip, in the header's table.  The peek gives the byte with no cycle and no effect, for
;; the instruction word's read-ahead (exec.lisp): a part that gives only some of the lines gives its own bits here, for
;; the fetch's cycles read them again on the bus
(defbusmap a2600-decode (:bits 16 :sizes (8) :open 0 :peek ((8 m6502-bus-peek8))
                         ;; a cycle's clocks come before its access (one WSYNC holds a read with RDY: the CPU repeats it. RDY
                         ;; never holds a write, so the cycle after a WSYNC always completes); the cartridge sees every
                         ;; access, whichever chip it selects, after the chip's own
                         :for ((isa.m6502::m6502-bus :before (a2600-cycle) :after-read (cart-snoop-bus a v 0)
                                                     :after-write (write-seen a v))))
  ;; the cartridge drives all eight lines
  (cart (:decode #x1000 #x1000) :read (setq *residue* (cart-byte a)) :write (cart-write a v) :peek (cart-peek a))
  ;; the TIA only some of them (tia.lisp)
  (tia  (:decode #x1080 #x0000) :read (tia-read a) :write (tia-write (logand a #x3F) v) :peek (tia-peek a))
  (ram  (:decode #x1280 #x0080) :read (setq *residue* (riot-ram-byte a)) :write (riot-ram-write a v)
                                :peek (riot-ram-byte a))
  (io   (:decode #x1280 #x0280) :read (setq *residue* (riot-io-read a)) :write (riot-io-write a v)
                                :peek (riot-io-peek a)))

(defun m6502-bus-idle ()
  "an internal cycle with no access: the NMOS core makes none [src/isa/m6502/cycle.lisp]"
  nil)
