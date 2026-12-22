;;;; base.lisp - the DS's build-time parameters of src/sys/gbads, the area it shares with the GBA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; What differs between the GBA and the DS in src/sys/gbads is a constant
;;;; here (XSPE_GBADS_PARAMS, machine.cmake), never a run-time test
;;;; (docs/design.md, "Zero cost"). The names are those of
;;;; src/sys/gba/base.lisp.

(in-package :sys.gbads)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *board-name* "nds" "the machine's name, first in its messages")
  (defparameter *board-cpu* "the ARM9" "the CPU, as the messages name it"))

(defconstant +ev-count+ 13)             ; the event slots (sched.lisp): the LCD, the ARM9's timers, the ARM7's three, its
                                        ; timers, the RTC
(defconstant +irq-mask+ #xFFFFFFFF)     ; every bit of IE and IF
(defconstant +bios-start+ #xFFFF0000)   ; the ARM9's BIOS's range, FFFF0000h on: a pc there is the HLE BIOS's
(defconstant +bios-end+ #x100000000)
(defconstant +bios-fetch-cycles+ 0)     ; the instruction's half cycle counts it
(defconstant +insns-per-cycle+ 2)       ; the ARM9 runs two instructions a bus cycle, as [SCARLETNX-NDS]
                                        ; src/nds/cpu/cpu.c charges its blocks
(defconstant +bios-idle-irq-cycles+ 64)  ; an IRQ with no handler set returns after these
(defconstant +bios-flags-width+ 32)     ; the bits of IntrWait's flags word the game's handler sets
(defconstant +bios-wait-regs+ 0)        ; not observed on a DS
(defconstant +board-cpus+ 2)          ; the ARM9 (0) and the ARM7 (1): each its timers and its IME, IE and IF
(defconstant +code-lines+ 1056768)      ; the recompiler's lines of code: main memory's, the ITCM's 4-byte lines
(defconstant +ev-timer7+ 8)            ; the ARM7's four timers' event slots, 8-11 (sched.lisp)
;; the ARM9 runs this many bus cycles at most before the ARM7 catches up: one in lle, which trades no accuracy for speed
(defconstant +board-slice+ (build-case (:services 32) (t 1)))
