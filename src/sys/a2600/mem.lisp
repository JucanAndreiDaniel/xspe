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

;;; ---- one cycle, and the WSYNC halt -----------------------------------------------------------------

(defun a2600-cycle ()
  "one CPU cycle: the TIA's three colour clocks, then the RIOT's clock, both before the access.
   The cycle is counted first, so the devices' work in the cycle is the cycle's own"
  (setq *cycles* (wrap 64 (+ *cycles* 1)))
  (tia-tick) (tia-tick) (tia-tick)
  (riot-tick)
  nil)

(defun a2600-hold (a)
  "the WSYNC halt: the CPU's RDY is low, so its read cycle is repeated with the address held,
   each held cycle a full one for the TIA (three colour clocks) and the RIOT, until the line's
   colour clock 0, where the latch clears and the read goes through [SPG TIA 1A 2.D; MCS6500
   'Ready (RDY)'; VCSFACTS bus.md]"
  (declare (type u16 a))
  (loop until (= *hclk* 0) do
    (a2600-cycle)
    (a2600-read a))
  (setq *wsync* 0)
  nil)

;;; ---- the decode's access ---------------------------------------------------------------------------

(defun a2600-read (a)
  "a read cycle's access at A: the byte on the data lines, the residue's bookkeeping"
  (declare (type u16 a))
  (let ((v (cond ((logbitp 12 a) (setq *residue* (cart-byte a)))  ; the cartridge drives all eight lines
                 ((not (logbitp 7 a)) (tia-read a))               ; the TIA only some of them (tia.lisp)
                 ((not (logbitp 9 a)) (setq *residue* (riot-ram-byte a)))
                 (t (setq *residue* (riot-io-read a))))))
    (declare (type u8 v))
    (cart-snoop-bus a v 0)
    v))

(defun a2600-write (a v)
  "a write cycle's access at A: the byte the CPU drives on the data lines becomes the residue"
  (declare (type u16 a) (type u8 v))
  (cond ((logbitp 12 a) (cart-write a v))
        ((not (logbitp 7 a)) (tia-write a v))
        ((not (logbitp 9 a)) (riot-ram-write a v))
        (t (riot-io-write a v)))
  (cart-snoop-bus a v 1)
  (setq *residue* v)
  nil)

;;; ---- the cycle functions (bus.lisp's) ----------------------------------------------------------------

(defun m6502-bus-read8 (a)
  "a read cycle: the WSYNC halt first, the cycle's clocks, then the access"
  (declare (type u16 a))
  (when (/= *wsync* 0) (a2600-hold a))
  (a2600-cycle)
  (a2600-read a))

(defun m6502-bus-write8 (a v)
  "a write cycle: the cycle's clocks, then the access. RDY never holds a write, so the cycle
   after a WSYNC always completes"
  (declare (type u16 a) (type u8 v))
  (a2600-cycle)
  (a2600-write a v)
  nil)

(defun m6502-bus-peek8 (a)
  "the byte at A with no cycle and no effect: the instruction word's read-ahead (exec.lisp).
   A part that gives only some of the lines gives its own bits here, for the fetch's cycles
   read them again on the bus"
  (declare (type u16 a))
  (cond ((logbitp 12 a) (cart-peek a))
        ((not (logbitp 7 a)) (tia-peek a))
        ((not (logbitp 9 a)) (riot-ram-byte a))
        (t (riot-io-peek a))))

(defun m6502-bus-idle ()
  "an internal cycle with no access: the NMOS core makes none [src/isa/m6502/cycle.lisp]"
  nil)
