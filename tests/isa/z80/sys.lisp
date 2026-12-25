;;;; sys.lisp - Zilog Z80 daisy-chain IEI/IEO priority, RETI release, IM 0 validation, and reset tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.z80)

(defparameter *fails* 0)

(defun chk (what got want)
  (unless (eql got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got #x~X want #x~X~%" what got want)))

(defun put-bytes (addr bytes)
  (let ((a addr))
    (dolist (b bytes)
      (mem-write 8 a b)
      (setq a (logand (+ a 1) #xFFFF)))))

(let ((cpu (make-z80)))
  ;; 1. 8-channel IEI/IEO daisy-chain: channel 0 (higher priority) blocks channel 1 until RETI (ED 4D)
  (z80-reset-sys cpu)
  (setf (z80-sp cpu) #x4000
        (z80-i cpu) #x10
        (z80-im cpu) 2
        (z80-iff1 cpu) 1
        (z80-iff2 cpu) 1)
  ;; IM 2 vector table at #x1000: vec #x04 -> ISR0 (#x0500), vec #x08 -> ISR1 (#x0600)
  (put-bytes #x1004 '(#x00 #x05))
  (put-bytes #x1008 '(#x00 #x06))
  ;; Main code at #x0200: NOP; NOP; HALT
  (setf (z80-pc cpu) #x0200)
  (put-bytes #x0200 '(#x00 #x00 #x76))
  ;; ISR0 at #x0500: LD A, #x11; EI; RETI (ED 4D)
  (put-bytes #x0500 '(#x3E #x11 #xFB #xED #x4D))
  ;; ISR1 at #x0600: LD B, #x22; EI; RETI (ED 4D)
  (put-bytes #x0600 '(#x06 #x22 #xFB #xED #x4D))
  ;; Raise both channel 1 (lower) and channel 0 (higher)
  (z80-daisy-raise cpu 1 #x08)
  (z80-daisy-raise cpu 0 #x04)
  ;; Step 1: services channel 0 -> PC = #x0500, ISR bit 0 set, IRQ deasserted while ch 0 in service
  (z80-step cpu)
  (chk "daisy-ch0-entry" (z80-pc cpu) #x0500)
  (chk "daisy-ch0-isr-set" (z80-daisy-isr cpu) #x01)
  (chk "daisy-ch1-blocked-by-ieo" (z80-irq cpu) 0)
  ;; Execute LD A, #x11; EI; RETI -> RETI clears ISR bit 0 and re-asserts IRQ for pending ch 1!
  (z80-run cpu 3)
  (chk "daisy-ch0-a" (z80-a cpu) #x11)
  (chk "daisy-ch0-reti-cleared-isr" (z80-daisy-isr cpu) 0)
  (chk "daisy-ch1-now-asserted" (z80-irq cpu) 1)
  ;; Next step services channel 1 -> PC = #x0600
  (z80-step cpu)
  (chk "daisy-ch1-entry" (z80-pc cpu) #x0600)
  (chk "daisy-ch1-isr-set" (z80-daisy-isr cpu) #x02)
  (z80-run cpu 3)
  (chk "daisy-ch1-b" (z80-b cpu) #x22)
  (chk "daisy-all-isr-clear" (z80-daisy-isr cpu) 0)

  ;; 2. IM 0: CALL nn (#xCD), JP nn (#xC3), RST (#xDF -> #x0018), and refusal of multi-byte #x21
  (z80-reset-sys cpu)
  (setf (z80-sp cpu) #x4000 (z80-pc cpu) #x0300 (z80-im cpu) 0
        (z80-iff1 cpu) 1 (z80-iff2 cpu) 1
        (z80-im0-lo cpu) #x34 (z80-im0-hi cpu) #x12)
  (z80-raise-irq cpu #xCD)
  (z80-step cpu)
  (chk "im0-call-pc" (z80-pc cpu) #x1234)
  (chk "im0-call-pushed-ret" (z80-rd16 (z80-sp cpu)) #x0300)

  ;; Unsupported multi-byte IM 0 opcode (#x21 = LD HL, nn) must set +exc-refused+
  (z80-reset-sys cpu)
  (setf (z80-sp cpu) #x4000 (z80-pc cpu) #x0300 (z80-im cpu) 0
        (z80-iff1 cpu) 1 (z80-iff2 cpu) 1)
  (z80-raise-irq cpu #x21)
  (z80-step cpu)
  (chk "im0-multibyte-refused-exc" (z80-exc cpu) +exc-refused+)
  (chk "im0-multibyte-refused-op" (z80-refused cpu) #x21)

  ;; 3. z80-reset clears daisy-chain and IM 0 operand latches (#41 regression)
  (z80-daisy-raise cpu 3 #x44)
  (setf (z80-daisy-isr cpu) #x08 (z80-im0-lo cpu) #xAA (z80-im0-hi cpu) #xBB)
  (z80-reset cpu)
  (chk "reset-daisy-pend" (z80-daisy-pending cpu) 0)
  (chk "reset-daisy-isr" (z80-daisy-isr cpu) 0)
  (chk "reset-im0-lo" (z80-im0-lo cpu) 0)
  (chk "reset-im0-hi" (z80-im0-hi cpu) 0)
  (chk "reset-daisy-vec3" (aref (z80-daisy-vec cpu) 3) #xFF))

(format t "z80_sys: ~D failures~%" *fails*)
(when (/= *fails* 0) (error "z80_sys failed"))
