;;;; cpu.lisp - the GBA's events run by the board's loop, and its summary.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The CPU (src/isa/a32, the model arm7tdmi), its exceptions and the run
;;;; loop are src/sys/gbads/cpu.lisp's: the ARM7TDMI's vectors are at 0, and
;;;; a pc below 4000h is the BIOS's (base.lisp); HALTCNT (io.lisp) and the
;;;; BIOS's Halt stop it until IE AND IF is not zero. This file runs the
;;;; GBA's events (sched.lisp's slots) and says the run's counts.

(in-package :sys.gba)

(defun board-event (slot at)
  "the event of SLOT, due at cycle AT, run"
  (declare (type u8 slot) (type u64 at))
  (case slot
    (0 (lcd-event))
    ((1 2 3 4) (timer-event (- slot 1) at))
    (5 (sound-mix-event at))
    (t (sound-seq-event at)))
  nil)

(defun board-say-summary ()
  (save-files-last (saves-flush))
  (bios-say-summary)
  (say 1 "run: DMA units " (udec *dma-units*) "; sound samples mixed " (udec *snd-samples*))
  (say 0 "run: instructions " (udec *insns*) ", frames " (udec *frames*) ", cycles " (udec *cycles*)
       ", SWIs " (udec *swi-count*) ", IRQs " (udec *irq-count*) ", pc " (hex (arm-pc *cpu*) 8))
  (say 1 "run: IME " (hex *ime* 1) ", IE " (hex *ie* 4) ", IF " (hex *if* 4) ", halted " (udec *halted*)
       ", cpsr " (hex (arm-cpsr *cpu*) 8) ", lr " (hex (gr 14) 8))
  (when (>= *fmt-verbose* 1) (say-regs))
  nil)
