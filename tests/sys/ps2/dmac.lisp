;;;; dmac.lisp - tests of the DMAC in the machine: CPCOND0, which BC0T and BC0F test, and D_STAT's two halves.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Through the registers the EE writes: the DMAC is enabled at boot, as the
;;;; console's kernel leaves it; CPCOND0 is 1 when every channel D_PCR's CPC
;;;; selects has its D_STAT CIS set ([EEUM] "D_PCR"; PCSX2's COP0.cpp), so a
;;;; program that starts a channel and loops on BC0F until it is done goes on
;;;; once the transfer ends.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun cpcond0 () (isa.mips:mips-cpcond0 *ee*))

(defun dmac-main ()
  (stage-reset)
  (kern-boot #x100000 0)
  (check "at boot, no channel selected: 1" (cpcond0) 1)
  (check "at boot, D_CTRL: DMAE" (io-read32 #x1000E000) 1)
  (io-write32 #x1000E020 1)                         ; D_PCR: CPC of channel 0 (VIF0)
  (check "VIF0 selected, its CIS clear: 0" (cpcond0) 0)
  (ram-write64 #x80000 0) (ram-write64 #x80008 0)   ; four VIF NOPs
  (io-write32 #x10008010 #x80000) (io-write32 #x10008020 1) (io-write32 #x10008000 #x101)
  (check "VIF0's transfer done, CIS set: 1" (cpcond0) 1)
  (io-write32 #x1000E020 3)
  (check "VIF1 selected too, its CIS clear: 0" (cpcond0) 0)
  (io-write32 #x1000E020 1)
  (check "back to VIF0 alone: 1" (cpcond0) 1)
  (io-write32 #x1000E010 1)
  (check "VIF0's CIS cleared: 0" (cpcond0) 0)
  ;; a channel held by D_ENABLEW's CPND starts when it clears, not through the DMAC's own registers
  (io-write32 #x1000F590 #x10000)
  (io-write32 #x10008010 #x80000) (io-write32 #x10008020 1) (io-write32 #x10008000 #x101)
  (check "held by CPND: not done, 0" (list (ldb (byte 1 8) (io-read32 #x10008000)) (cpcond0)) '(1 0))
  (io-write32 #x1000F590 0)
  (check "CPND cleared: the transfer ran, 1" (list (ldb (byte 1 8) (io-read32 #x10008000)) (cpcond0)) '(0 1))
  ;; D_STAT ([EEUM] "D_STAT"): a 1 written clears a channel's CIS, and turns its CIM over
  (io-write32 #x1000E010 #x3FF)
  (check "D_STAT: every CIS cleared, no CIM touched" (io-read32 #x1000E010) 0)
  (io-write32 #x1000E010 #x30000)
  (check "D_STAT: two CIM turned on" (io-read32 #x1000E010) #x30000)
  (io-write32 #x1000E010 #x50000)
  (check "D_STAT: one turned off again, a third on, the second kept" (io-read32 #x1000E010) #x60000)
  (io-write32 #x1000E010 #x60000)
  (check "D_STAT: both off" (io-read32 #x1000E010) 0)
  ;; a channel's registers end before +100h: STR's bit there starts nothing
  (io-write32 #x10008010 #x80000) (io-write32 #x10008020 1)
  (io-write32 #x10008100 #x101)
  (check "a word 100h past VIF0's CHCR: the channel stands, its QWC kept" (list (io-read32 #x1000E010) (io-read32 #x10008020)) '(0 1))
  nil)

(dmac-main)
