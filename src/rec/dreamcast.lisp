;;;; dreamcast.lisp - the Dreamcast's SH-4 recompiled: the machine's facts (guest.lisp, DEFINE-REC-MACHINE).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(define-rec-machine :sys.dreamcast isa.sh::sh4
  :step isa.sh::sh4-step :steps sys.dreamcast::dreamcast-step-block :insns sys.dreamcast::*insns*
  :clock (:one sys.dreamcast::dreamcast-step :each cpi
          :now sys.dreamcast::*now* :next-event sys.dreamcast::*next-event* :events sys.dreamcast::run-events
          :limit sys.dreamcast::*insn-limit* :waits (= (isa.sh::sh-stop cpu) 1))
  ;; a CPU that sleeps or stopped, a branch to take, a delay slot, addresses that are translated, an interrupt to take
  :pending ((/= (isa.sh::sh-stop cpu) 0) (/= (isa.sh::sh-taken cpu) 0) isa.sh::sh-slot
            (logbitp 0 (isa.sh::sh-mmucr cpu)) (rec-sh-irq-pending-p cpu)))
