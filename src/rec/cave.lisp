;;;; cave.lisp - CAVE arcade board binding to the shared 68000 recompiler (src/rec/m68k.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(define-rec-m68k-machine
  :step sys.cave::cave-step
  :step-block sys.cave::cave-step-block
  :peek16 sys.cave::cave-peek16
  :cycles sys.cave::cave-cycles
  :bus-clocks sys.cave::+bus-clocks+
  :now sys.cave::*now*
  :next-event sys.cave::*next-event*
  :insns sys.cave::*insns*
  :insn-limit sys.cave::*insn-limit*
  :machine :sys.cave
  :rom-size sys.cave::*prom-size*
  :rom-max #x080000)
