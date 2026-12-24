;;;; mem.lisp - the NES's memory map under the 2A03, its bus cycles, the data bus, the sprite DMA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NESDEV] "CPU memory map", "Open bus behavior", "DMA". The map:
;;;;
;;;;   $0000-$1FFF  2 KiB of RAM, mirrored every $800
;;;;   $2000-$3FFF  the PPU's eight registers, mirrored every 8 (ppu.lisp)
;;;;   $4000-$4013  the APU's channels (write only), $4015 its status (apu.lisp)
;;;;   $4014        the sprite DMA's page (write only)
;;;;   $4016-$4017  the controllers (pad.lisp); $4017's write the frame counter
;;;;   $4018-$401F  the APU's test registers: nothing, on a retail console
;;;;   $4020-$FFFF  the cartridge (cart.lisp)
;;;;
;;;; The data bus holds the last byte read or written (*BUS*): a read where
;;;; nothing drives the lines gives it, and a register that drives only some
;;;; lines gives it in the others ($4015's bit 5, the controllers' bits 5-7).
;;;; $4015 is read inside the 2A03 and leaves the bus as it was.
;;;;
;;;; Each read or write of the CPU is one cycle, twelve master clocks, which
;;;; move the PPU's dots and the APU around the access: five before a read and
;;;; seven after it, seven before a write and five after (where a cycle's
;;;; access falls between the 2C02's dots: a choice, the read's and the write's
;;;; edges of the CPU's clock [NESDEV "CPU pin out and signal description", M2]),
;;;; the APU's cycle at its start; at its end the CPU samples the PPU's NMI
;;;; output, whose rising edge is its NMI [NESDEV "NMI", "CPU interrupts"]. The sprite DMA ($4014) halts the CPU at its
;;;; next read cycle: the CPU's read repeated in a halt cycle, then in an
;;;; alignment cycle when the next would not be a get (even) cycle, then 256
;;;; reads of the page, each with its write to $2004: 513 or 514 cycles. The
;;;; DMC's DMA takes its byte the same way (DMC-DMA), first when both wait.

(in-package :sys.nes)

(declaim (type u8 *bus* *dma-pending* *dma-page* *nmi-seen*))
(defparameter *bus* 0)                  ; the external data bus
(declaim (type u8 *ibus*))
(defparameter *ibus* 0)                 ; the 2A03's internal data bus (NES-READ)
(defparameter *dma-pending* 0)          ; 1: a sprite DMA written, waiting for a read cycle
(defparameter *dma-page* 0)
(defparameter *nmi-seen* 0)             ; the PPU's NMI output at the last cycle's sample (CYCLE-END)

(defun cycle-end (after)
  "a CPU cycle's second half, AFTER master clocks: the edge detector takes the NMI output a master clock before
   the cycle's end, so a dot that falls on the end is the next cycle's, and an output that rose and fell within
   the half is not seen [ACCURACYCOIN \"NMI at VBlank end\": enabled on the cycle VBlank ends, the NMI comes when
   the flag clears on the cycle's last master clock, not when it clears a dot earlier]"
  (declare (type u8 after))
  (master-step (- after 1))
  (when (and (= *nmi-line* 1) (= *nmi-seen* 0)) (setf (m6502-nmi *cpu*) 1))
  (setq *nmi-seen* *nmi-line*)
  ;; the IRQ line's level, taken at the same point: an MMC3 IRQ raised by a dot on the cycle's last master clock is
  ;; the next cycle's [blargg's mmc3_test_2 4-scanline_timing]
  (setf (m6502-irq *cpu*) (if (= *irq-sources* 0) 0 1))
  (master-step 1)
  nil)

(defun master-step (n)
  "N master clocks: the PPU's dots that fall in them"
  (declare (type u8 n))
  (setq *master* (+ *master* n))
  (loop while (>= *master* *ppu-next*) do
    (ppu-dot)
    (setq *ppu-next* (+ *ppu-next* *dot-div*)))
  nil)

(defun cycle-begin (before)
  "a CPU cycle's start: counted, BEFORE master clocks, the APU's cycle"
  (declare (type u8 before))
  (setq *cycles* (wrap 64 (+ *cycles* 1)))
  (master-step before)
  (apu-cycle)
  (pad-cycle (if (get-cycle-p) 0 1))
  nil)

;;; ---- the map: NES-BUS-READ8, -WRITE8, NES-PEEK8 ---------------------------------------------------

(defun nes-oam-request (v)
  "$4014: the page of the sprite DMA, which halts the CPU at its next read cycle"
  (declare (type u8 v))
  (setq *dma-page* v *dma-pending* 1)
  nil)

;; the first line that has the address and the direction answers: a register that is read only or write only lets the
;; other direction go on to the lines after it
(defbusmap nes-bus (:bits 16 :sizes (8) :open 0 :peek ((8 nes-peek8))
                    ;; the data bus keeps the last byte that it carried: every write's, and a read's by its line, but
                    ;; $4015's: that register is read inside the 2A03, onto its internal data bus only, and its bit 5
                    ;; is that bus's; every CPU access drives the internal bus, the DMAs only the external one
                    ;; [ACCURACYCOIN "Open Bus", error 7; "Internal Data Bus"]
                    :for ((nes :before-write (setq *bus* v))))
  (ram        #x0000 #x2000 :ram +ram+ :mirror #x800 :after-read (setq *bus* v) :share 300000)
  (ppu        #x2000 #x2000 :read (ppu-read (logand a 7)) :write (ppu-write (logand a 7) v) :peek (values *latch*)
              :after-read (setq *bus* v) :share 50000)
  (oam-dma    #x4014 1 :write (nes-oam-request v))
  (apu-status #x4015 1 :read (logior (apu-status) (logand *ibus* #x20)) :peek (values *bus*))
  (pad-0      #x4016 1 :read (logior (pad-read 0) (logand *bus* #xE0)) :write (pad-strobe v) :peek (values *bus*)
              :after-read (setq *bus* v))
  (pad-1      #x4017 1 :read (logior (pad-read 1) (logand *bus* #xE0)) :peek (values *bus*) :after-read (setq *bus* v))
  (apu        #x4000 #x18 :write (apu-write a v))
  ;; the APU's test registers: nothing, on a retail console
  (apu-test   #x4018 #x08 :write :ignored :access :wo)
  (no-drive   #x4000 #x20 :value *bus* :access :ro)
  (cart       #x4020 #xBFE0 :read (cart-read a *bus*) :write (cart-write a v) :after-read (setq *bus* v) :quiet t
              :share 600000))

(defun read-cycle (a)
  "a read cycle at A; PPUSTATUS's sprite flags are the ones at the cycle's end (ppu.lisp)"
  (declare (type u16 a))
  (cycle-begin *read-at*)
  (let ((v (nes-read8 a)))
    (declare (type u8 v))
    (cycle-end (- *cpu-div* *read-at*))
    (when (and (>= a #x2000) (< a #x4000) (= (logand a 7) 2))
      (setq v (logior (logand v #x9F) (ash *s0hit* 6) (ash *ovf* 5)) *bus* v))
    (setq *ibus* v)
    v))

(defun write-cycle (a v)
  (declare (type u16 a) (type u8 v))
  (cycle-begin *write-at*)
  (nes-write8 a v)
  (setq *ibus* v)
  (cycle-end (- *cpu-div* *write-at*))
  nil)

;; what drives the external data bus while a DMA reads: the 2A03's registers are not on it
(defbusmap nes-outside (:bits 16 :sizes (8) :access :ro :open 0)
  (registers #x4000 #x20 :value *bus*)
  (others    #x0000 #x10000 :map nes-bus))

;; a DMA's read, the CPU halted at a read of its own: bits 31-16 are the CPU's address, 15-0 the DMA's. The 2A03 decodes its
;; registers from the CPU's bits 15-5 and the DMA's 4-0. With the CPU in $4000-$401F the register at $4000 | (D & $1F)
;; answers as well: $4015 inside the 2A03, its value taken where nothing outside drives D, and a controller port with its
;; bits 0-4 over the byte's 5-7. With the CPU elsewhere $4000-$401F are open bus to the DMA [ACCURACYCOIN "APU Register
;; Activation", "DMC DMA Bus Conflicts"; NESDEV "DMA"]
(defbusmap nes-dma (:bits 32 :sizes (8) :access :ro :open 0)
  (status-rom (:decode #xFFE0801F #x40008015) :map nes-outside :after-read (apu-status))
  (status-ram (:decode #xFFE0E01F #x40006015) :when (prg-ram-on-p 0) :map nes-outside :after-read (apu-status))
  (status     (:decode #xFFE0001F #x40000015) :before-read (nes-outside-read8 a)
              :read (logior (apu-status) (logand *ibus* #x20)))
  (pad-0      (:decode #xFFE0001F #x40000016) :read (logior (logand (nes-outside-read8 a) #xE0) (pad-read 0)))
  (pad-1      (:decode #xFFE0001F #x40000017) :read (logior (logand (nes-outside-read8 a) #xE0) (pad-read 1)))
  (outside    #x00000000 #x100000000 :map nes-outside))

(defun dma-read-cycle (d a)
  "a DMA's read cycle at D, the CPU halted at its read of A. A byte from outside stays on the bus; the internal data bus
   keeps the CPU's byte [ACCURACYCOIN \"Internal Data Bus\"]"
  (declare (type u16 d a))
  (cycle-begin *read-at*)
  (let ((v (nes-dma-read8 (logior (ash a 16) d))))
    (declare (type u8 v))
    (setq *bus* v)
    (cycle-end (- *cpu-div* *read-at*))
    v))

(defun dmc-due-p ()
  "a DMC DMA scheduled, its halt cycle reached"
  (and (= *dmc-dma* 1) (>= (+ *cycles* 1) *dmc-dma-at*)))

(defun dmc-finish (a from)
  "the DMC DMA halted at cycle FROM: no-op cycles (the CPU's read of A repeated) until a get cycle two or more
   after the halt, then the sample's byte read there; a cut DMA (DMC-CYCLE) ends after the halt"
  (declare (type u16 a) (type u64 from))
  (if (= *dmc-abort* 1)
      (setq *dmc-dma* 0 *dmc-abort* 0)
      (progn
        (loop until (and (= (logand (+ *cycles* 1) 1) 0) (>= (+ *cycles* 1) (+ from 2))) do (read-cycle a))
        (dmc-byte (dma-read-cycle *dmc-cur* a))))
  nil)

(defun dmc-dma (a)
  "the DMC's DMA, the CPU halted at its read of A: the halt cycle, a dummy one, an alignment one when the next
   would be a put cycle, then the byte read on a get cycle, each no-op cycle the CPU's read repeated; a halt
   delayed past its cycle by a write takes no cycle when the sample was stopped [NESDEV \"DMA\"]"
  (declare (type u16 a))
  (setf (m6502-held *cpu*) 1)
  (if (and (= *dmc-abort* 1) (> (+ *cycles* 1) *dmc-dma-at*))
      (setq *dmc-dma* 0 *dmc-abort* 0)
      (let ((from (+ *cycles* 1)))
        (declare (type u64 from))
        (read-cycle a)                                ; the halt
        (dmc-finish a from)))
  nil)

(defun oam-dma (a)
  "the sprite DMA, the CPU halted at its read of A"
  (declare (type u16 a))
  (setq *dma-pending* 0)
  (setf (m6502-held *cpu*) 1)
  (let ((due 0) (i 0))
    (declare (type u64 due) (type u16 i))
    ;; a DMC DMA due at the halt or the alignment counts its own halt from there
    (when (dmc-due-p) (setq due (max *dmc-dma-at* (+ *cycles* 1))))
    (read-cycle a)                                    ; the halt
    (when (and (= due 0) (dmc-due-p)) (setq due (max *dmc-dma-at* (+ *cycles* 1))))
    (when (= (logand *cycles* 1) 0) (read-cycle a))   ; the alignment: the next is a put cycle
    ;; each get cycle reads the page's next byte, and the put after it writes it to $2004; a DMC DMA that came due
    ;; meanwhile takes a get cycle two or more after its halt, and the sprite DMA realigns on the put after it
    (loop while (< i 256) do
      (when (and (= due 0) (dmc-due-p)) (setq due (max *dmc-dma-at* (+ *cycles* 1))))
      ;; a cut DMC DMA's halt is one the sprite DMA already holds: it costs nothing here
      (when (and (/= due 0) (= *dmc-abort* 1)) (setq *dmc-dma* 0 *dmc-abort* 0 due 0))
      (if (and (/= due 0) (>= (+ *cycles* 1) (+ due 2)))
          (progn (dmc-byte (dma-read-cycle *dmc-cur* a))
                 (read-cycle a)
                 (setq due 0))
          (progn (write-cycle #x2004 (dma-read-cycle (logior (ash *dma-page* 8) i) a))
                 (setq i (+ i 1)))))
    ;; one due at the end goes on past it
    (when (and (= due 0) (dmc-due-p)) (setq due (max *dmc-dma-at* (+ *cycles* 1))))
    (when (/= due 0) (dmc-finish a due)))
  nil)

;;; ---- the cycle functions (src/isa/m6502/bus.lisp's) ---------------------------------------------------

(defun m6502-bus-read8 (a)
  "a read cycle, after the sprite DMA when one waits"
  (declare (type u32 a))
  ;; both due: the sprite DMA halts the CPU and the DMC's takes its cycles inside it
  (when (= *dma-pending* 1) (oam-dma (logand a #xFFFF)))
  (when (dmc-due-p) (dmc-dma (logand a #xFFFF)))
  (read-cycle (logand a #xFFFF)))

(defun m6502-bus-write8 (a v)
  (declare (type u32 a) (type (unsigned-byte 8) v))
  (write-cycle (logand a #xFFFF) v))

(defun m6502-bus-peek8 (a)
  (declare (type u32 a))
  (nes-peek8 (logand a #xFFFF)))

(defun m6502-bus-idle ()
  "an internal cycle (none on the 2A03's NMOS core)"
  (cycle-begin *read-at*)
  (cycle-end (- *cpu-div* *read-at*))
  nil)
