;;;; wiiu.lisp - the Wii U's Espresso recompiled: the machine's facts (guest.lisp, DEFINE-REC-MACHINE).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(define-rec-machine :sys.wiiu isa.ppc::ppu
  :step ppu-step :steps sys.wiiu::wiiu-steps :insns sys.wiiu::*insns* :entries :guest
  :clock (:one sys.wiiu::wiiu-step-one :each cpi :now sys.wiiu::*now* :next-event sys.wiiu::*next-event*
          :limit sys.wiiu::*insn-limit* :links (not (rec-i386-p)))
  :takes sys.wiiu::wiiu-handle-exception
  :pending ((/= sys.wiiu::*wiiu-stop* 0) (/= (sys.wiiu::wiiu-irq-due-p cpu) 0))
  ;; Espresso's 8 IBAT/8 DBATs (128 KiB grain); code and HLE thunks live at 02000000h..03FFFFFFh
  :translate (:by isa.ppc:ppc-translate :reads isa.ppc::bat-reads :grain #x20000 :native nil))

(rec-ppu-guest (rec-host-tilings 'isa.ppc::ppu))
