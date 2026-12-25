;;;; sys.lisp - MOS 6502 / WDC 65C02S / WDC 65C816S system-mode vectors, ABORTB, and WAI tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.m6502)

(defparameter *fails* 0)

(defun chk (what got want)
  (unless (eql got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got #x~X want #x~X~%" what got want)))

(defun set-vec16 (addr val)
  (mem-write 8 addr (logand val #xFF))
  (mem-write 8 (+ addr 1) (logand (ash val -8) #xFF)))

(let ((cpu (make-m6502)))
  ;; 1. m6502-sys-init + w65c816 RESET vector -> Emulation mode (E=1) at #x0400
  (set-vec16 #xFFFC #x0400)
  (set-vec16 #xFFF8 #x0800) ; Emulation ABORT vector
  (set-vec16 #xFFE8 #x0900) ; Native ABORT vector
  (set-vec16 #xFFFE #x0A00) ; Emulation IRQ vector
  (m6502-sys-init cpu)
  (chk "sys-init-pending" (m6502-int-pending-p cpu) 1)
  (w65c816-step cpu)
  (chk "c816-rst-pc" (m6502-pc cpu) #x0400)
  (chk "c816-rst-emu" (m6502-native-p cpu) 0)
  (chk "c816-vec-abort-e" (m6502-vector-addr cpu +m6502-vec-abort+) #xFFF8)
  (chk "c816-vec-irq-e" (m6502-vector-addr cpu +m6502-vec-irq+) #xFFFE)

  ;; 2. 65C816 Emulation-mode ABORTB enters #xFFF8
  (m6502-raise-abort cpu)
  (w65c816-step cpu)
  (chk "c816-abort-emu-pc" (m6502-pc cpu) #x0800)
  (chk "c816-abort-cleared" (m6502-abort cpu) 0)

  ;; 3. Switch to Native mode (CLC; XCE = #x18 #xFB) + Native-mode ABORTB enters #xFFE8 and pushes 4 bytes
  (mem-write 8 #x0800 #x18) ; CLC
  (mem-write 8 #x0801 #xFB) ; XCE -> E=0 (Native mode)
  (mem-write 8 #x0802 #xEA) ; NOP
  (w65c816-step cpu)
  (w65c816-step cpu)
  (chk "c816-native-now" (m6502-native-p cpu) 1)
  (chk "c816-vec-abort-n" (m6502-vector-addr cpu +m6502-vec-abort+) #xFFE8)
  (chk "c816-vec-irq-n" (m6502-vector-addr cpu +m6502-vec-irq+) #xFFEE)
  (setf (m6502-pbr cpu) #x02 (m6502-dbr cpu) #x05)
  (chk "c816-pc24" (m6502-pc24 cpu) #x020802)
  (chk "c816-data24" (m6502-data24 cpu #x1234) #x051234)
  (let ((sp-before (m6502-s cpu)))
    (m6502-raise-abort cpu)
    (w65c816-step cpu)
    (chk "c816-abort-native-pc" (m6502-pc cpu) #x0900)
    (chk "c816-abort-native-pbr0" (m6502-pbr cpu) 0)
    (chk "c816-abort-native-push4" (- sp-before (m6502-s cpu)) 4))

  ;; 4. WAI wakeup by ABORTB: releases w65c816, does NOT release w65c02s (#42 regression)
  (mem-write 8 #x0900 #xCB) ; WAI
  (w65c816-step cpu)
  (chk "c816-wai-halted" (m6502-halt cpu) +halt-wai+)
  (m6502-raise-abort cpu)
  (w65c816-step cpu)
  (chk "c816-wai-abort-woke" (m6502-halt cpu) +halt-run+)
  (chk "c816-wai-abort-pc" (m6502-pc cpu) #x0900)

  ;; On w65c02s, ABORT pin does not exist -> WAI must stay halted until IRQ/NMI
  (m6502-sys-init cpu)
  (set-vec16 #xFFFC #x0500)
  (mem-write 8 #x0500 #xCB) ; WAI
  (mem-write 8 #x0501 #xEA) ; NOP
  (w65c02s-step cpu)       ; RESET -> #x0500
  (w65c02s-step cpu)       ; WAI -> halted
  (chk "c02s-wai-halted" (m6502-halt cpu) +halt-wai+)
  (m6502-raise-abort cpu)
  (w65c02s-step cpu)       ; must remain in WAI!
  (chk "c02s-wai-ignores-abort" (m6502-halt cpu) +halt-wai+)
  (m6502-clear-abort cpu)
  (m6502-raise-irq cpu)
  (w65c02s-step cpu)       ; IRQ releases WAI (I=1 so continues to NOP at #x0501)
  (chk "c02s-wai-irq-releases" (m6502-halt cpu) +halt-run+))

(format t "m6502_sys: ~D failures~%" *fails*)
(when (/= *fails* 0) (error "m6502_sys failed"))
