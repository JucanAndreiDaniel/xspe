;;;; sys.lisp - MC6801/MC6803/HD6303 internal I/O page, 16-bit timer TOF/OCF/ICF, SCI, and TRAP tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.m6800)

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

(defun set-vec (vec addr)
  (mem-write 8 vec (ash addr -8))
  (mem-write 8 (+ vec 1) (logand addr #xFF)))

(let ((cpu (make-m6800)))
  (dotimes (i #x1000) (mem-write 8 i 0))

  ;; 1. CPU instructions to #x0000..#x001F route to internal I/O page in sys-mode (#35 regression)
  (set-vec +vec-reset+ #x0400)
  (set-vec +vec-tof+   #x0500)
  (set-vec +vec-sci+   #x0540)
  (set-vec +vec-trap+  #x0580)
  ;; Program at #x0400: LDS #$02FF; LDAA #$04 (ETOI); STAA $08 (TCSR); LDAA $08; CLI; NOP; NOP
  (put-bytes #x0400 '(#x8E #x02 #xFF       ; LDS #$02FF
                     #x86 #x04             ; LDAA #$04 (ETOI)
                     #x97 #x08             ; STAA $08 -> writes internal TCSR!
                     #x96 #x08             ; LDAA $08 -> reads internal TCSR!
                     #x0E                  ; CLI
                     #x01                  ; NOP
                     #x01))                ; NOP
  ;; TOF ISR at #x0500: LDAA $09 (FRCH alone - must NOT clear TOF!); LDAB $08 (TCSR); LDAA $09 (FRCH - clears TOF!); RTI
  (put-bytes #x0500 '(#x96 #x09            ; LDAA $09 (FRCH without prior TCSR read)
                     #xD6 #x08            ; LDAB $08 (TCSR -> arms TOF clear)
                     #x96 #x09            ; LDAA $09 (FRCH -> clears TOF!)
                     #x3B))               ; RTI
  ;; Reset with plain m6800-reset, then verify m6800-step-sys forces sys-mode = 1 (#43 regression)
  (m6800-reset cpu)
  (chk "plain-reset-sys0" (m6800-sys-mode cpu) 0)
  (m6800-step-sys cpu) ; LDS
  (chk "step-sys-enables-sys-mode" (m6800-sys-mode cpu) 1)
  (m6800-step-sys cpu) ; LDAA #$04
  (m6800-step-sys cpu) ; STAA $08 -> TCSR = 4 (and flat RAM $0008 stays 0)
  (chk "io-tcsr-written" (m6800-tcsr cpu) #x04)
  (chk "io-flat-ram-untouched" (mem-read 8 #x0008) 0)
  (m6800-step-sys cpu) ; LDAA $08
  (chk "io-tcsr-read-back" (m6800-a cpu) #x04)
  (m6800-step-sys cpu) ; CLI

  ;; 2. Timer overflow sets TOF, triggers #xFFF2 ISR; FRCH alone keeps TOF, TCSR+FRCH clears TOF (#35)
  (setf (m6800-frc cpu) #xFFFE)
  (m6800-step-sys cpu) ; NOP (2 cycles) -> FRC wraps #xFFFE -> #x0000 -> TOF latched!
  (chk "timer-tof-latched" (logand (m6800-tcsr cpu) +tcsr-tof+) +tcsr-tof+)
  (chk "timer-tof-irq-asserted" (m6800-tof cpu) 1)
  (m6800-step-sys cpu) ; takes TOF interrupt -> PC = #x0500
  (chk "timer-tof-vector" (m6800-pc cpu) #x0500)
  (m6800-step-sys cpu) ; LDAA $09 alone -> TOF must STILL be set!
  (chk "tof-still-set-without-tcsr-read" (logand (m6800-tcsr cpu) +tcsr-tof+) +tcsr-tof+)
  (m6800-step-sys cpu) ; LDAB $08 -> arms TOF clear
  (chk "tof-armed" (m6800-tcsr-tof-armed cpu) 1)
  (m6800-step-sys cpu) ; LDAA $09 -> clears TOF and deasserts TOF IRQ!
  (chk "tof-cleared-after-tcsr-frch" (logand (m6800-tcsr cpu) +tcsr-tof+) 0)
  (chk "tof-irq-cleared" (m6800-tof cpu) 0)

  ;; 3. SCI receive triggers #xFFF0 and reading RDR ($12) clears RDRF
  (m6800-reset-sys cpu)
  (setf (m6800-sp cpu) #x02FF (m6800-cc cpu) #xC0) ; CC.I = 0
  (m6800-io-write cpu #x11 (logior +trcsr-re+ +trcsr-rie+))
  (m6800-sci-rx cpu #x5A)
  (chk "sci-irq-asserted" (m6800-sci cpu) 1)
  (m6800-step-sys cpu) ; enters #x0540
  (chk "sci-vector" (m6800-pc cpu) #x0540)
  (chk "sci-rdr-read" (m6800-io-read cpu #x12) #x5A)
  (chk "sci-irq-cleared" (m6800-sci cpu) 0)

  ;; 4. HD6303 illegal opcode (#x00) traps to #xFFEE when sys-mode = 1
  (m6800-reset-sys cpu)
  (setf (m6800-sp cpu) #x02FF (m6800-pc cpu) #x0600)
  (mem-write 8 #x0600 #x00) ; illegal opcode on MC6800/HD6303
  (m6800-step-sys cpu)
  (chk "hd6303-trap-vector" (m6800-pc cpu) #x0580)
  (chk "hd6303-trap-exc0" (m6800-exc cpu) 0))

(format t "m6800_sys: ~D failures~%" *fails*)
(when (/= *fails* 0) (error "m6800_sys failed"))
